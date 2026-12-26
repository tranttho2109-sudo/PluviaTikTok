#import "TC6Net.h"
#import <Security/Security.h>
#import <CoreGraphics/CoreGraphics.h>
#import <zlib.h>
#import <sys/types.h>
#import <sys/socket.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#import <netdb.h>
#import <unistd.h>
#import <errno.h>
#import <string.h>

#import "mbedtls/net_sockets.h"
#import "mbedtls/ssl.h"
#import "mbedtls/entropy.h"
#import "mbedtls/ctr_drbg.h"
#import "mbedtls/error.h"
#import "webp/decode.h"

@implementation TC6HTTPResponse
@end

// ============================================================================
// iOS 6 Safe SecRandomCopyBytes Entropy Source (Zero _getentropy Dependency!)
// ============================================================================
static int TC6EntropyCallback(void *data, unsigned char *output, size_t len, size_t *olen) {
    (void)data;
    if (SecRandomCopyBytes(kSecRandomDefault, len, output) == 0) {
        *olen = len;
        return 0;
    }
    return MBEDTLS_ERR_ENTROPY_SOURCE_FAILED;
}

NSString *TC6PercentEncode(NSString *str) {
    if (!str || str.length == 0) return @"";
    CFStringRef escaped = CFURLCreateStringByAddingPercentEscapes(
        kCFAllocatorDefault,
        (__bridge CFStringRef)str,
        NULL,
        CFSTR("!*'();:@&=+$,/?%#[] "),
        kCFStringEncodingUTF8
    );
    if (!escaped) return @"";
    return (__bridge_transfer NSString *)escaped;
}

NSData *TC6Base64Decode(NSString *b64) {
    if (!b64 || b64.length == 0) return nil;
    // Strip data:image/...;base64, prefix if present
    NSRange comma = [b64 rangeOfString:@","];
    if (comma.location != NSNotFound && comma.location < 48) {
        b64 = [b64 substringFromIndex:comma.location + 1];
    }
    static const signed char kDec[256] = {
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,62,-1,-1,-1,63,
        52,53,54,55,56,57,58,59,60,61,-1,-1,-1,-2,-1,-1,
        -1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9,10,11,12,13,14,
        15,16,17,18,19,20,21,22,23,24,25,-1,-1,-1,-1,-1,
        -1,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,
        41,42,43,44,45,46,47,48,49,50,51,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,
        -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1
    };
    NSData *ascii = [b64 dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:YES];
    const unsigned char *inBytes = (const unsigned char *)[ascii bytes];
    NSUInteger inLen = [ascii length];
    NSMutableData *out = [NSMutableData dataWithCapacity:(inLen * 3) / 4 + 4];
    unsigned int buf = 0;
    int bits = 0;
    for (NSUInteger i = 0; i < inLen; i++) {
        signed char v = kDec[inBytes[i]];
        if (v == -2) break;
        if (v < 0) continue;
        buf = (buf << 6) | (unsigned int)v;
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            unsigned char b = (unsigned char)((buf >> bits) & 0xFFu);
            [out appendBytes:&b length:1];
        }
    }
    return out;
}

// ============================================================================
// Low-Level TCP + mbedTLS Transport Session
// ============================================================================
typedef struct {
    int fd;
    BOOL useTLS;
    mbedtls_ssl_context ssl;
    mbedtls_ssl_config conf;
    mbedtls_entropy_context entropy;
    mbedtls_ctr_drbg_context ctr_drbg;
} TC6Conn;

static void TC6ConnClose(TC6Conn *c) {
    if (!c) return;
    if (c->useTLS) {
        mbedtls_ssl_close_notify(&c->ssl);
        mbedtls_ssl_free(&c->ssl);
        mbedtls_ssl_config_free(&c->conf);
        mbedtls_ctr_drbg_free(&c->ctr_drbg);
        mbedtls_entropy_free(&c->entropy);
    }
    if (c->fd >= 0) {
        close(c->fd);
        c->fd = -1;
    }
}

static int TC6BioSend(void *ctx, const unsigned char *buf, size_t len) {
    int fd = *(int *)ctx;
    ssize_t ret = send(fd, buf, len, 0);
    if (ret < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK) return MBEDTLS_ERR_SSL_WANT_WRITE;
        return MBEDTLS_ERR_NET_SEND_FAILED;
    }
    return (int)ret;
}

static int TC6BioRecv(void *ctx, unsigned char *buf, size_t len) {
    int fd = *(int *)ctx;
    ssize_t ret = recv(fd, buf, len, 0);
    if (ret < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK) return MBEDTLS_ERR_SSL_WANT_READ;
        return MBEDTLS_ERR_NET_RECV_FAILED;
    }
    return (int)ret;
}

static BOOL TC6ConnOpen(TC6Conn *c, NSString *host, NSInteger port, BOOL useTLS, int timeoutSec, NSString **errOut) {
    memset(c, 0, sizeof(TC6Conn));
    c->fd = -1;
    c->useTLS = useTLS;

    char portStr[16];
    snprintf(portStr, sizeof(portStr), "%ld", (long)port);
    struct addrinfo hints, *res = NULL, *p = NULL;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;

    int gai = getaddrinfo([host UTF8String], portStr, &hints, &res);
    if (gai != 0 || !res) {
        if (errOut) *errOut = [NSString stringWithFormat:@"DNS failed for %@", host];
        return NO;
    }

    int fd = -1;
    for (p = res; p != NULL; p = p->ai_next) {
        fd = socket(p->ai_family, p->ai_socktype, p->ai_protocol);
        if (fd < 0) continue;
        int one = 1;
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
        struct timeval tv;
        tv.tv_sec = timeoutSec;
        tv.tv_usec = 0;
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
        if (connect(fd, p->ai_addr, p->ai_addrlen) == 0) {
            break;
        }
        close(fd);
        fd = -1;
    }
    freeaddrinfo(res);

    if (fd < 0) {
        if (errOut) *errOut = [NSString stringWithFormat:@"Connect failed: %@:%ld", host, (long)port];
        return NO;
    }
    c->fd = fd;

    if (!useTLS) return YES;

    mbedtls_ssl_init(&c->ssl);
    mbedtls_ssl_config_init(&c->conf);
    mbedtls_ctr_drbg_init(&c->ctr_drbg);
    mbedtls_entropy_init(&c->entropy);
    mbedtls_entropy_add_source(&c->entropy, TC6EntropyCallback, NULL, 32, MBEDTLS_ENTROPY_SOURCE_STRONG);

    const char *pers = "tokclassic6_tls";
    int rc = mbedtls_ctr_drbg_seed(&c->ctr_drbg, mbedtls_entropy_func, &c->entropy,
                                   (const unsigned char *)pers, strlen(pers));
    if (rc != 0) {
        if (errOut) *errOut = @"DRBG seed failed";
        TC6ConnClose(c);
        return NO;
    }

    rc = mbedtls_ssl_config_defaults(&c->conf, MBEDTLS_SSL_IS_CLIENT,
                                     MBEDTLS_SSL_TRANSPORT_STREAM, MBEDTLS_SSL_PRESET_DEFAULT);
    if (rc != 0) {
        if (errOut) *errOut = @"SSL config failed";
        TC6ConnClose(c);
        return NO;
    }

    mbedtls_ssl_conf_authmode(&c->conf, MBEDTLS_SSL_VERIFY_NONE);
    mbedtls_ssl_conf_rng(&c->conf, mbedtls_ctr_drbg_random, &c->ctr_drbg);

    rc = mbedtls_ssl_setup(&c->ssl, &c->conf);
    if (rc == 0) rc = mbedtls_ssl_set_hostname(&c->ssl, [host UTF8String]);
    if (rc != 0) {
        if (errOut) *errOut = @"SSL setup failed";
        TC6ConnClose(c);
        return NO;
    }

    mbedtls_ssl_set_bio(&c->ssl, &c->fd, TC6BioSend, TC6BioRecv, NULL);
    while ((rc = mbedtls_ssl_handshake(&c->ssl)) != 0) {
        if (rc != MBEDTLS_ERR_SSL_WANT_READ && rc != MBEDTLS_ERR_SSL_WANT_WRITE) {
            if (errOut) *errOut = [NSString stringWithFormat:@"TLS handshake failed (-0x%04x)", (unsigned int)(-rc)];
            TC6ConnClose(c);
            return NO;
        }
    }
    return YES;
}

static BOOL TC6ConnWriteAll(TC6Conn *c, const unsigned char *data, size_t len) {
    size_t sent = 0;
    while (sent < len) {
        int n = 0;
        if (c->useTLS) {
            n = mbedtls_ssl_write(&c->ssl, data + sent, len - sent);
            if (n == MBEDTLS_ERR_SSL_WANT_WRITE || n == MBEDTLS_ERR_SSL_WANT_READ) continue;
        } else {
            ssize_t r = send(c->fd, data + sent, len - sent, 0);
            n = (int)r;
        }
        if (n <= 0) return NO;
        sent += (size_t)n;
    }
    return YES;
}

static int TC6ConnReadSome(TC6Conn *c, unsigned char *buf, size_t maxLen) {
    if (c->useTLS) {
        int n = 0;
        do {
            n = mbedtls_ssl_read(&c->ssl, buf, maxLen);
        } while (n == MBEDTLS_ERR_SSL_WANT_READ || n == MBEDTLS_ERR_SSL_WANT_WRITE);
        if (n == MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY) return 0;
        return n;
    } else {
        ssize_t r = recv(c->fd, buf, maxLen, 0);
        return (int)r;
    }
}

static NSData *TC6GunzipData(NSData *gz) {
    if (!gz || gz.length < 2) return gz;
    const unsigned char *b = (const unsigned char *)[gz bytes];
    if (!(b[0] == 0x1f && b[1] == 0x8b)) return gz;

    z_stream zs;
    memset(&zs, 0, sizeof(zs));
    zs.next_in = (Bytef *)[gz bytes];
    zs.avail_in = (uInt)[gz length];
    if (inflateInit2(&zs, 16 + MAX_WBITS) != Z_OK) return gz;

    NSMutableData *out = [NSMutableData dataWithCapacity:gz.length * 3];
    unsigned char tmp[8192];
    int status = Z_OK;
    while (status == Z_OK) {
        zs.next_out = tmp;
        zs.avail_out = sizeof(tmp);
        status = inflate(&zs, Z_NO_FLUSH);
        size_t have = sizeof(tmp) - zs.avail_out;
        if (have > 0) [out appendBytes:tmp length:have];
    }
    inflateEnd(&zs);
    return (out.length > 0) ? out : gz;
}

static NSData *TC6DecodeChunked(NSData *raw) {
    const unsigned char *bytes = (const unsigned char *)[raw bytes];
    NSUInteger len = [raw length];
    NSMutableData *out = [NSMutableData dataWithCapacity:len];
    NSUInteger pos = 0;
    while (pos < len) {
        // Find \r\n
        NSUInteger lineEnd = pos;
        while (lineEnd + 1 < len && !(bytes[lineEnd] == '\r' && bytes[lineEnd + 1] == '\n')) {
            lineEnd++;
        }
        if (lineEnd + 1 >= len) break;
        char hexBuf[32];
        NSUInteger hLen = MIN((NSUInteger)31, lineEnd - pos);
        memcpy(hexBuf, bytes + pos, hLen);
        hexBuf[hLen] = '\0';
        char *semi = strchr(hexBuf, ';');
        if (semi) *semi = '\0';
        unsigned long chunkSize = strtoul(hexBuf, NULL, 16);
        pos = lineEnd + 2;
        if (chunkSize == 0) break;
        if (pos + chunkSize > len) {
            [out appendBytes:(bytes + pos) length:(len - pos)];
            break;
        }
        [out appendBytes:(bytes + pos) length:(NSUInteger)chunkSize];
        pos += (NSUInteger)chunkSize;
        if (pos + 1 < len && bytes[pos] == '\r' && bytes[pos + 1] == '\n') pos += 2;
    }
    return out;
}

static NSString *TC6URLPathAndQuery(NSURL *url) {
    NSString *abs = [url absoluteString];
    NSRange schemeEnd = [abs rangeOfString:@"://"];
    if (schemeEnd.location == NSNotFound) return @"/";
    NSUInteger afterScheme = schemeEnd.location + 3;
    NSRange slash = [abs rangeOfString:@"/" options:0 range:NSMakeRange(afterScheme, abs.length - afterScheme)];
    if (slash.location == NSNotFound) return @"/";
    NSString *tail = [abs substringFromIndex:slash.location];
    NSRange hash = [tail rangeOfString:@"#"];
    if (hash.location != NSNotFound) tail = [tail substringToIndex:hash.location];
    return tail.length > 0 ? tail : @"/";
}

TC6HTTPResponse *TC6NetRequestSync(NSString *urlString,
                                   NSString *method,
                                   NSDictionary *extraHeaders,
                                   NSData *requestBody,
                                   NSInteger maxRedirects) {
    NSString *curURL = urlString;
    NSString *curMethod = (method.length > 0) ? method : @"GET";
    NSData *curBody = requestBody;
    NSInteger hops = (maxRedirects >= 0) ? maxRedirects : 0;

    for (NSInteger hop = 0; hop <= hops; hop++) {
        TC6HTTPResponse *resp = [[TC6HTTPResponse alloc] init];
        resp.finalURL = curURL;
        if (curURL.length == 0) {
            resp.errorMessage = @"Empty URL";
            return resp;
        }

        NSURL *url = [NSURL URLWithString:curURL];
        if (!url || !url.host) {
            resp.errorMessage = @"Invalid URL";
            return resp;
        }

        BOOL useTLS = [[url.scheme lowercaseString] isEqualToString:@"https"];
        NSInteger port = url.port ? [url.port integerValue] : (useTLS ? 443 : 80);
        NSString *host = url.host;
        NSString *path = TC6URLPathAndQuery(url);

        TC6Conn *conn = (TC6Conn *)calloc(1, sizeof(TC6Conn));
        if (!conn) {
            resp.errorMessage = @"Out of memory";
            return resp;
        }
        NSString *errStr = nil;
        if (!TC6ConnOpen(conn, host, port, useTLS, 14, &errStr)) {
            free(conn);
            resp.errorMessage = errStr;
            return resp;
        }

        NSMutableString *reqHdr = [NSMutableString stringWithFormat:@"%@ %@ HTTP/1.1\r\nHost: %@\r\nConnection: close\r\n",
                                   curMethod, path, host];
        BOOL hasUA = NO, hasAE = NO;
        NSString *lowerHost = [host lowercaseString];
        BOOL isTikTokOfficialHost = ([lowerHost isEqualToString:@"tiktok.com"] || [lowerHost hasSuffix:@".tiktok.com"]);
        if (extraHeaders) {
            for (NSString *k in extraHeaders) {
                NSString *lk = [k lowercaseString];
                if ([lk isEqualToString:@"cookie"] && !isTikTokOfficialHost) continue;
                if ([lk isEqualToString:@"user-agent"]) hasUA = YES;
                if ([lk isEqualToString:@"accept-encoding"]) hasAE = YES;
                [reqHdr appendFormat:@"%@: %@\r\n", k, [extraHeaders objectForKey:k]];
            }
        }
        if (!hasUA) {
            [reqHdr appendString:@"User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36\r\n"];
        }
        if (!hasAE) {
            [reqHdr appendString:@"Accept-Encoding: gzip\r\n"];
        }
        if (curBody.length > 0) {
            [reqHdr appendFormat:@"Content-Length: %lu\r\n", (unsigned long)curBody.length];
        }
        [reqHdr appendString:@"\r\n"];

        NSData *hdrData = [reqHdr dataUsingEncoding:NSUTF8StringEncoding];
        BOOL writeOK = TC6ConnWriteAll(conn, (const unsigned char *)[hdrData bytes], [hdrData length]);
        if (writeOK && curBody.length > 0) {
            writeOK = TC6ConnWriteAll(conn, (const unsigned char *)[curBody bytes], [curBody length]);
        }
        if (!writeOK) {
            TC6ConnClose(conn);
            free(conn);
            resp.errorMessage = @"Write failed";
            return resp;
        }

        NSMutableData *raw = [NSMutableData dataWithCapacity:16384];
        unsigned char *buf = (unsigned char *)malloc(8192);
        const NSUInteger kMaxResponseBytes = 4 * 1024 * 1024;
        if (buf) {
            while (raw.length < kMaxResponseBytes) {
                int n = TC6ConnReadSome(conn, buf, 8192);
                if (n <= 0) break;
                [raw appendBytes:buf length:(NSUInteger)n];
            }
            free(buf);
        }
        TC6ConnClose(conn);
        free(conn);

        if (raw.length < 12) {
            resp.errorMessage = @"Empty response";
            return resp;
        }

        const unsigned char *rb = (const unsigned char *)[raw bytes];
        NSUInteger sepPos = NSNotFound;
        for (NSUInteger i = 0; i + 3 < raw.length; i++) {
            if (rb[i] == '\r' && rb[i + 1] == '\n' && rb[i + 2] == '\r' && rb[i + 3] == '\n') {
                sepPos = i;
                break;
            }
        }
        if (sepPos == NSNotFound) {
            resp.errorMessage = @"Malformed HTTP headers";
            return resp;
        }

        NSString *hdrStr = [[NSString alloc] initWithBytes:rb length:sepPos encoding:NSISOLatin1StringEncoding];
        NSArray *lines = [hdrStr componentsSeparatedByString:@"\r\n"];
        if (lines.count > 0) {
            NSArray *parts = [[lines objectAtIndex:0] componentsSeparatedByString:@" "];
            if (parts.count >= 2) resp.statusCode = [[parts objectAtIndex:1] integerValue];
        }

        NSMutableDictionary *hdrDict = [NSMutableDictionary dictionary];
        NSMutableArray *cookies = [NSMutableArray array];
        for (NSUInteger i = 1; i < lines.count; i++) {
            NSString *line = [lines objectAtIndex:i];
            NSRange colon = [line rangeOfString:@":"];
            if (colon.location == NSNotFound) continue;
            NSString *k = [[line substringToIndex:colon.location] lowercaseString];
            NSString *v = [[line substringFromIndex:colon.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([k isEqualToString:@"set-cookie"]) {
                [cookies addObject:v];
            }
            [hdrDict setObject:v forKey:k];
        }
        resp.headers = hdrDict;
        resp.setCookies = cookies;

        if ((resp.statusCode == 301 || resp.statusCode == 302 || resp.statusCode == 303 ||
             resp.statusCode == 307 || resp.statusCode == 308) && hop < hops) {
            NSString *loc = [hdrDict objectForKey:@"location"];
            if (loc.length > 0) {
                NSURL *nextURL = [NSURL URLWithString:loc relativeToURL:url];
                NSString *nextAbs = [nextURL absoluteString];
                if (nextAbs.length > 0) {
                    curURL = nextAbs;
                    if (resp.statusCode == 303) {
                        curMethod = @"GET";
                        curBody = nil;
                    }
                    continue;
                }
            }
        }

        NSUInteger bodyStart = sepPos + 4;
        NSData *bodyData = (bodyStart < raw.length)
            ? [NSData dataWithBytes:(rb + bodyStart) length:(raw.length - bodyStart)]
            : [NSData data];

        NSString *te = [[hdrDict objectForKey:@"transfer-encoding"] lowercaseString];
        if (te && [te rangeOfString:@"chunked"].location != NSNotFound) {
            bodyData = TC6DecodeChunked(bodyData);
        }
        NSString *ce = [[hdrDict objectForKey:@"content-encoding"] lowercaseString];
        if (ce && [ce rangeOfString:@"gzip"].location != NSNotFound) {
            bodyData = TC6GunzipData(bodyData);
        }
        resp.body = bodyData;
        return resp;
    }

    TC6HTTPResponse *fallback = [[TC6HTTPResponse alloc] init];
    fallback.finalURL = curURL;
    fallback.errorMessage = @"Too many redirects";
    return fallback;
}

void TC6NetRequestAsync(NSString *urlString,
                        NSString *method,
                        NSDictionary *extraHeaders,
                        NSData *requestBody,
                        void (^completion)(TC6HTTPResponse *response)) {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        TC6HTTPResponse *r = TC6NetRequestSync(urlString, method, extraHeaders, requestBody, 4);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(r);
        });
    });
}

// ============================================================================
// Native WebP (libwebp) + JPEG/PNG Image Decoder
// ============================================================================
static void TC6WebPFreeCallback(void *info, const void *data, size_t size) {
    (void)info;
    (void)size;
    WebPFree((void *)data);
}

UIImage *TC6DecodeImageData(NSData *data) {
    if (!data || data.length < 12) return nil;
    const uint8_t *bytes = (const uint8_t *)[data bytes];
    BOOL isWebP = (bytes[0] == 'R' && bytes[1] == 'I' && bytes[2] == 'F' && bytes[3] == 'F' &&
                   bytes[8] == 'W' && bytes[9] == 'E' && bytes[10] == 'B' && bytes[11] == 'P');
    if (isWebP) {
        int w = 0, h = 0;
        uint8_t *rgba = WebPDecodeRGBA(bytes, (size_t)data.length, &w, &h);
        if (!rgba || w <= 0 || h <= 0) {
            if (rgba) WebPFree(rgba);
            return nil;
        }
        size_t byteCount = (size_t)w * (size_t)h * 4;
        CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, rgba, byteCount, TC6WebPFreeCallback);
        if (!provider) {
            WebPFree(rgba);
            return nil;
        }
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGBitmapInfo bmpInfo = (CGBitmapInfo)((uint32_t)kCGImageAlphaLast | (uint32_t)kCGBitmapByteOrder32Big);
        CGImageRef cgImg = CGImageCreate((size_t)w, (size_t)h, 8, 32, (size_t)w * 4, cs,
                                         bmpInfo, provider, NULL, true, kCGRenderingIntentDefault);
        CGColorSpaceRelease(cs);
        CGDataProviderRelease(provider);
        if (!cgImg) return nil;
        UIImage *img = [UIImage imageWithCGImage:cgImg scale:1.0f orientation:UIImageOrientationUp];
        CGImageRelease(cgImg);
        return img;
    }
    return [UIImage imageWithData:data];
}

// ============================================================================
// iOS Keychain Storage for TikTok sessionid
// ============================================================================
static NSString * const kTC6KeychainService = @"com.solidglass.tokclassic6";
static NSString * const kTC6KeychainAccount = @"tiktok_sessionid";

NSString *TC6KeychainGetSessionID(void) {
    NSMutableDictionary *q = [NSMutableDictionary dictionary];
    [q setObject:(__bridge id)kSecClassGenericPassword forKey:(__bridge id)kSecClass];
    [q setObject:kTC6KeychainService forKey:(__bridge id)kSecAttrService];
    [q setObject:kTC6KeychainAccount forKey:(__bridge id)kSecAttrAccount];
    [q setObject:(__bridge id)kCFBooleanTrue forKey:(__bridge id)kSecReturnData];
    [q setObject:(__bridge id)kSecMatchLimitOne forKey:(__bridge id)kSecMatchLimit];

    CFTypeRef result = NULL;
    OSStatus st = SecItemCopyMatching((__bridge CFDictionaryRef)q, &result);
    if (st == errSecSuccess && result) {
        NSData *d = (__bridge_transfer NSData *)result;
        return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    }
    return @"";
}

void TC6KeychainSetSessionID(NSString *sessionId) {
    NSMutableDictionary *q = [NSMutableDictionary dictionary];
    [q setObject:(__bridge id)kSecClassGenericPassword forKey:(__bridge id)kSecClass];
    [q setObject:kTC6KeychainService forKey:(__bridge id)kSecAttrService];
    [q setObject:kTC6KeychainAccount forKey:(__bridge id)kSecAttrAccount];
    SecItemDelete((__bridge CFDictionaryRef)q);

    if (sessionId.length > 0) {
        NSData *d = [sessionId dataUsingEncoding:NSUTF8StringEncoding];
        [q setObject:d forKey:(__bridge id)kSecValueData];
        SecItemAdd((__bridge CFDictionaryRef)q, NULL);
    }
}

// ============================================================================
// TC6ImageCache (mbedTLS + libwebp Async Cache)
// ============================================================================
@interface TC6ImageCache ()
@property (nonatomic, strong) NSCache *memCache;
@property (nonatomic, strong) NSMutableDictionary *inFlight;
@property (nonatomic, strong) NSOperationQueue *queue;
@end

@implementation TC6ImageCache

+ (TC6ImageCache *)sharedCache {
    static TC6ImageCache *sCache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sCache = [[TC6ImageCache alloc] init];
    });
    return sCache;
}

- (id)init {
    self = [super init];
    if (self) {
        self.memCache = [[NSCache alloc] init];
        self.memCache.countLimit = 90;
        self.inFlight = [NSMutableDictionary dictionary];
        self.queue = [[NSOperationQueue alloc] init];
        self.queue.maxConcurrentOperationCount = 4;
    }
    return self;
}

- (UIImage *)cachedImageForURL:(NSString *)urlString {
    if (urlString.length == 0) return nil;
    return [self.memCache objectForKey:urlString];
}

- (void)loadImageForURL:(NSString *)urlString completion:(void (^)(UIImage *image))completion {
    if (urlString.length == 0) {
        if (completion) completion(nil);
        return;
    }
    UIImage *cached = [self.memCache objectForKey:urlString];
    if (cached) {
        if (completion) completion(cached);
        return;
    }
    NSMutableArray *cbs = [self.inFlight objectForKey:urlString];
    if (cbs) {
        if (completion) [cbs addObject:[completion copy]];
        return;
    }
    cbs = [NSMutableArray array];
    if (completion) [cbs addObject:[completion copy]];
    [self.inFlight setObject:cbs forKey:urlString];

    __weak TC6ImageCache *weakSelf = self;
    [self.queue addOperationWithBlock:^{
        NSDictionary *hdr = [NSDictionary dictionaryWithObject:@"https://www.tiktok.com/" forKey:@"Referer"];
        TC6HTTPResponse *r = TC6NetRequestSync(urlString, @"GET", hdr, nil, 4);
        UIImage *img = (r.statusCode == 200 || r.statusCode == 206) ? TC6DecodeImageData(r.body) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            TC6ImageCache *strongSelf = weakSelf;
            if (!strongSelf) return;
            if (img) [strongSelf.memCache setObject:img forKey:urlString];
            NSArray *list = [[strongSelf.inFlight objectForKey:urlString] copy];
            [strongSelf.inFlight removeObjectForKey:urlString];
            for (void (^cb)(UIImage *) in list) cb(img);
        });
    }];
}

- (void)clearCache {
    [self.memCache removeAllObjects];
}

@end

// ============================================================================
// In-App Localhost HTTP Range Streaming Proxy (AVPlayer -> mbedTLS TikTok CDN!)
// ============================================================================
@interface TC6VideoProxy ()
@property (nonatomic, assign) int listenFD;
@property (nonatomic, assign) uint16_t port;
@property (nonatomic, strong) NSMutableDictionary *urlMap;
@property (nonatomic, assign) NSUInteger nextId;
@property (nonatomic, strong) NSObject *mapLock;
@end

@implementation TC6VideoProxy

+ (TC6VideoProxy *)sharedProxy {
    static TC6VideoProxy *sProxy = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sProxy = [[TC6VideoProxy alloc] init];
    });
    return sProxy;
}

- (id)init {
    self = [super init];
    if (self) {
        self.listenFD = -1;
        self.urlMap = [NSMutableDictionary dictionary];
        self.mapLock = [[NSObject alloc] init];
    }
    return self;
}

- (uint16_t)listeningPort {
    return self.port;
}

- (BOOL)startIfNeeded {
    if (self.listenFD >= 0 && self.port > 0) return YES;

    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return NO;
    int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = 0;

    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        close(fd);
        return NO;
    }
    socklen_t alen = sizeof(addr);
    if (getsockname(fd, (struct sockaddr *)&addr, &alen) != 0) {
        close(fd);
        return NO;
    }
    if (listen(fd, 16) != 0) {
        close(fd);
        return NO;
    }

    self.listenFD = fd;
    self.port = ntohs(addr.sin_port);

    __weak TC6VideoProxy *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        while (1) {
            TC6VideoProxy *strongSelf = weakSelf;
            if (!strongSelf || strongSelf.listenFD < 0) break;
            struct sockaddr_in caddr;
            socklen_t clen = sizeof(caddr);
            int clientFD = accept(strongSelf.listenFD, (struct sockaddr *)&caddr, &clen);
            if (clientFD < 0) {
                if (errno == EINTR) continue;
                break;
            }
            int noSig = 1;
            setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &noSig, sizeof(noSig));
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                [strongSelf handleLocalClient:clientFD];
            });
        }
    });
    return YES;
}

- (NSURL *)proxyURLForRemoteURL:(NSString *)remoteURL {
    if (remoteURL.length == 0) return nil;
    if (![self startIfNeeded]) return [NSURL URLWithString:remoteURL];
    NSString *key = nil;
    @synchronized(self.mapLock) {
        self.nextId++;
        key = [NSString stringWithFormat:@"v%lu", (unsigned long)self.nextId];
        [self.urlMap setObject:remoteURL forKey:key];
        if (self.urlMap.count > 80) {
            NSArray *keys = [self.urlMap allKeys];
            for (NSUInteger i = 0; i < 30 && i < keys.count; i++) {
                NSString *k = [keys objectAtIndex:i];
                if (![k isEqualToString:key]) [self.urlMap removeObjectForKey:k];
            }
        }
    }
    return [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u/%@.mp4", (unsigned int)self.port, key]];
}

static BOOL TC6SendAllFD(int fd, const unsigned char *data, size_t len) {
    size_t sent = 0;
    while (sent < len) {
        ssize_t n = send(fd, data + sent, len - sent, 0);
        if (n <= 0) return NO;
        sent += (size_t)n;
    }
    return YES;
}

- (void)handleLocalClient:(int)clientFD {
    struct timeval tv;
    tv.tv_sec = 10;
    tv.tv_usec = 0;
    setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

    char *reqBuf = (char *)malloc(4096);
    if (!reqBuf) {
        close(clientFD);
        return;
    }
    ssize_t n = recv(clientFD, reqBuf, 4095, 0);
    if (n <= 0) {
        free(reqBuf);
        close(clientFD);
        return;
    }
    reqBuf[n] = '\0';

    NSString *reqStr = [[NSString alloc] initWithBytes:reqBuf length:(NSUInteger)n encoding:NSISOLatin1StringEncoding];
    free(reqBuf);
    NSArray *lines = [reqStr componentsSeparatedByString:@"\r\n"];
    if (lines.count == 0) {
        close(clientFD);
        return;
    }
    NSArray *firstParts = [[lines objectAtIndex:0] componentsSeparatedByString:@" "];
    if (firstParts.count < 2) {
        close(clientFD);
        return;
    }
    NSString *method = [firstParts objectAtIndex:0];
    NSString *path = [firstParts objectAtIndex:1];
    NSString *rangeHeader = nil;
    for (NSUInteger i = 1; i < lines.count; i++) {
        NSString *line = [lines objectAtIndex:i];
        if ([[line lowercaseString] hasPrefix:@"range:"]) {
            rangeHeader = [[line substringFromIndex:6] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            break;
        }
    }

    // Extract key from "/v123.mp4"
    NSString *key = [path stringByReplacingOccurrencesOfString:@"/" withString:@""];
    key = [key stringByReplacingOccurrencesOfString:@".mp4" withString:@""];
    NSString *remoteURL = nil;
    @synchronized(self.mapLock) {
        remoteURL = [self.urlMap objectForKey:key];
    }
    if (remoteURL.length == 0) {
        const char *nf = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        TC6SendAllFD(clientFD, (const unsigned char *)nf, strlen(nf));
        close(clientFD);
        return;
    }

    // Stream from remote HTTPS/HTTP via mbedTLS (up to 4 redirect hops)
    NSString *curURL = remoteURL;
    TC6Conn *up = (TC6Conn *)calloc(1, sizeof(TC6Conn));
    if (!up) {
        close(clientFD);
        return;
    }
    BOOL connected = NO;
    NSMutableData *upHdrBuf = nil;
    NSUInteger sepPos = NSNotFound;
    NSInteger statusCode = 0;
    NSMutableDictionary *upHeaders = nil;

    unsigned char *tmp = (unsigned char *)malloc(4096);
    for (int hop = 0; hop < 5 && tmp != NULL; hop++) {
        NSURL *u = [NSURL URLWithString:curURL];
        if (!u || !u.host) break;
        BOOL useTLS = [[u.scheme lowercaseString] isEqualToString:@"https"];
        NSInteger port = u.port ? [u.port integerValue] : (useTLS ? 443 : 80);
        NSString *upPath = TC6URLPathAndQuery(u);

        if (!TC6ConnOpen(up, u.host, port, useTLS, 14, NULL)) break;

        NSMutableString *outReq = [NSMutableString stringWithFormat:
            @"%@ %@ HTTP/1.1\r\nHost: %@\r\nUser-Agent: Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X)\r\nReferer: https://www.tiktok.com/\r\nAccept: */*\r\nConnection: close\r\n",
            method, upPath, u.host];
        if (rangeHeader.length > 0) {
            [outReq appendFormat:@"Range: %@\r\n", rangeHeader];
        }
        [outReq appendString:@"\r\n"];

        NSData *rd = [outReq dataUsingEncoding:NSUTF8StringEncoding];
        if (!TC6ConnWriteAll(up, (const unsigned char *)[rd bytes], [rd length])) {
            TC6ConnClose(up);
            break;
        }

        // Read until \r\n\r\n
        upHdrBuf = [NSMutableData dataWithCapacity:8192];
        sepPos = NSNotFound;
        while (upHdrBuf.length < 32768) {
            int r = TC6ConnReadSome(up, tmp, 4096);
            if (r <= 0) break;
            [upHdrBuf appendBytes:tmp length:(NSUInteger)r];
            const unsigned char *b = (const unsigned char *)[upHdrBuf bytes];
            for (NSUInteger i = 0; i + 3 < upHdrBuf.length; i++) {
                if (b[i] == '\r' && b[i + 1] == '\n' && b[i + 2] == '\r' && b[i + 3] == '\n') {
                    sepPos = i;
                    break;
                }
            }
            if (sepPos != NSNotFound) break;
        }
        if (sepPos == NSNotFound) {
            TC6ConnClose(up);
            break;
        }

        NSString *hs = [[NSString alloc] initWithBytes:[upHdrBuf bytes] length:sepPos encoding:NSISOLatin1StringEncoding];
        NSArray *hl = [hs componentsSeparatedByString:@"\r\n"];
        statusCode = 0;
        if (hl.count > 0) {
            NSArray *sp = [[hl objectAtIndex:0] componentsSeparatedByString:@" "];
            if (sp.count >= 2) statusCode = [[sp objectAtIndex:1] integerValue];
        }
        upHeaders = [NSMutableDictionary dictionary];
        for (NSUInteger i = 1; i < hl.count; i++) {
            NSString *line = [hl objectAtIndex:i];
            NSRange c = [line rangeOfString:@":"];
            if (c.location == NSNotFound) continue;
            NSString *k = [[line substringToIndex:c.location] lowercaseString];
            NSString *v = [[line substringFromIndex:c.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            [upHeaders setObject:v forKey:k];
        }

        if ((statusCode == 301 || statusCode == 302 || statusCode == 307 || statusCode == 308) && [upHeaders objectForKey:@"location"]) {
            NSString *loc = [upHeaders objectForKey:@"location"];
            TC6ConnClose(up);
            curURL = [[NSURL URLWithString:loc relativeToURL:u] absoluteString];
            continue;
        }

        connected = YES;
        break;
    }
    if (tmp) free(tmp);

    if (!connected || sepPos == NSNotFound) {
        free(up);
        const char *err = "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        TC6SendAllFD(clientFD, (const unsigned char *)err, strlen(err));
        close(clientFD);
        return;
    }

    // Forward clean response headers to AVPlayer
    NSString *statusText = (statusCode == 206) ? @"Partial Content" : @"OK";
    NSMutableString *clientResp = [NSMutableString stringWithFormat:@"HTTP/1.1 %ld %@\r\n", (long)statusCode, statusText];
    NSString *ct = [upHeaders objectForKey:@"content-type"];
    [clientResp appendFormat:@"Content-Type: %@\r\n", ct.length > 0 ? ct : @"video/mp4"];
    if ([upHeaders objectForKey:@"content-length"]) {
        [clientResp appendFormat:@"Content-Length: %@\r\n", [upHeaders objectForKey:@"content-length"]];
    }
    if ([upHeaders objectForKey:@"content-range"]) {
        [clientResp appendFormat:@"Content-Range: %@\r\n", [upHeaders objectForKey:@"content-range"]];
    }
    [clientResp appendString:@"Accept-Ranges: bytes\r\nConnection: close\r\n\r\n"];

    NSData *respHdrData = [clientResp dataUsingEncoding:NSUTF8StringEncoding];
    BOOL ok = TC6SendAllFD(clientFD, (const unsigned char *)[respHdrData bytes], [respHdrData length]);

    // Forward leftover body bytes already read with header
    NSUInteger bodyStart = sepPos + 4;
    if (ok && ![method isEqualToString:@"HEAD"] && bodyStart < upHdrBuf.length) {
        const unsigned char *b = (const unsigned char *)[upHdrBuf bytes];
        ok = TC6SendAllFD(clientFD, b + bodyStart, upHdrBuf.length - bodyStart);
    }

    // Stream remaining bytes 16 KB at a time directly from mbedTLS -> AVPlayer
    if (ok && ![method isEqualToString:@"HEAD"]) {
        unsigned char *streamBuf = (unsigned char *)malloc(16384);
        if (streamBuf) {
            while (1) {
                int r = TC6ConnReadSome(up, streamBuf, 16384);
                if (r <= 0) break;
                if (!TC6SendAllFD(clientFD, streamBuf, (size_t)r)) break;
            }
            free(streamBuf);
        }
    }

    TC6ConnClose(up);
    free(up);
    close(clientFD);
}

@end

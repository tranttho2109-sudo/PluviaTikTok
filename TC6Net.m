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
#import <stdio.h>
#import <sys/stat.h>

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
        if (n == MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY || n == MBEDTLS_ERR_SSL_CONN_EOF) return 0;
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
        self.memCache.countLimit = 32;
        self.inFlight = [NSMutableDictionary dictionary];
        self.queue = [[NSOperationQueue alloc] init];
        self.queue.maxConcurrentOperationCount = 2;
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
// TC6DownloadToken (Instant Socket Interrupt on Swipe!)
// ============================================================================
@interface TC6DownloadToken ()
@property (nonatomic, assign) int socketFD;
- (void)attachSocketFD:(int)fd;
- (void)detachSocketFD;
@end

@implementation TC6DownloadToken

- (id)init {
    self = [super init];
    if (self) {
        self.socketFD = -1;
        self.cancelled = NO;
    }
    return self;
}

- (void)attachSocketFD:(int)fd {
    BOOL shouldShut = NO;
    @synchronized(self) {
        self.socketFD = fd;
        shouldShut = self.cancelled;
    }
    if (shouldShut && fd >= 0) {
        shutdown(fd, SHUT_RDWR);
    }
}

- (void)detachSocketFD {
    @synchronized(self) {
        self.socketFD = -1;
    }
}

- (void)cancel {
    int fdToShut = -1;
    @synchronized(self) {
        self.cancelled = YES;
        fdToShut = self.socketFD;
    }
    if (fdToShut >= 0) {
        shutdown(fdToShut, SHUT_RDWR);
    }
}

@end

// ============================================================================
// Single-Connection Local MP4 Cache & Prefetcher (1 TLS Handshake per Video!)
// ============================================================================
static BOOL TC6BufferLooksLikeMP4(const unsigned char *buf, size_t len) {
    if (!buf || len < 12) return NO;
    size_t limit = (len < 64) ? len : 64;
    for (size_t i = 0; i + 4 <= limit; i++) {
        if ((buf[i] == 'f' && buf[i + 1] == 't' && buf[i + 2] == 'y' && buf[i + 3] == 'p') ||
            (buf[i] == 'm' && buf[i + 1] == 'o' && buf[i + 2] == 'o' && buf[i + 3] == 'v') ||
            (buf[i] == 'm' && buf[i + 1] == 'd' && buf[i + 2] == 'a' && buf[i + 3] == 't')) {
            return YES;
        }
    }
    return NO;
}

static NSString *TC6SanitizeCacheKey(NSString *key) {
    if (key.length == 0) return @"vid";
    NSMutableString *out = [NSMutableString stringWithCapacity:key.length];
    for (NSUInteger i = 0; i < key.length && out.length < 48; i++) {
        unichar ch = [key characterAtIndex:i];
        if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
            (ch >= '0' && ch <= '9') || ch == '_' || ch == '-') {
            [out appendFormat:@"%C", ch];
        }
    }
    return out.length > 0 ? out : @"vid";
}

static BOOL TC6BufferContainsFourCC(const unsigned char *buf, size_t len, char a, char b, char c, char d) {
    if (!buf || len < 4) return NO;
    for (size_t i = 0; i + 4 <= len; i++) {
        if (buf[i] == (unsigned char)a && buf[i + 1] == (unsigned char)b &&
            buf[i + 2] == (unsigned char)c && buf[i + 3] == (unsigned char)d) {
            return YES;
        }
    }
    return NO;
}

static BOOL TC6BufferContainsUnsupportedCodec(const unsigned char *buf, size_t len) {
    if (!buf || len < 16) return NO;
    // Only scan when MP4 sample-description box ('stsd') is present in this chunk,
    // and never reject if standard H.264 ('avc1') is present!
    if (!TC6BufferContainsFourCC(buf, len, 's', 't', 's', 'd')) return NO;
    if (TC6BufferContainsFourCC(buf, len, 'a', 'v', 'c', '1') ||
        TC6BufferContainsFourCC(buf, len, 'a', 'v', 'c', '3')) {
        return NO;
    }
    return (TC6BufferContainsFourCC(buf, len, 'h', 'v', 'c', '1') ||
            TC6BufferContainsFourCC(buf, len, 'h', 'e', 'v', '1') ||
            TC6BufferContainsFourCC(buf, len, 'a', 'v', '0', '1'));
}

static BOOL TC6MP4FileHasUnsupportedCodec(const char *path) {
    FILE *fp = fopen(path, "rb");
    if (!fp) return NO;
    if (fseek(fp, 0, SEEK_END) != 0) { fclose(fp); return NO; }
    long fsize = ftell(fp);
    if (fsize <= 0) { fclose(fp); return NO; }

    size_t scanLen = 65536;
    unsigned char *buf = (unsigned char *)malloc(scanLen);
    if (!buf) { fclose(fp); return NO; }

    BOOL unsupported = NO;
    fseek(fp, 0, SEEK_SET);
    size_t n1 = fread(buf, 1, scanLen, fp);
    if (n1 >= 4 && TC6BufferContainsUnsupportedCodec(buf, n1)) {
        unsupported = YES;
    }
    if (!unsupported && fsize > (long)scanLen) {
        long tailStart = fsize - (long)scanLen;
        if (fseek(fp, tailStart, SEEK_SET) == 0) {
            size_t n2 = fread(buf, 1, scanLen, fp);
            if (n2 >= 4 && TC6BufferContainsUnsupportedCodec(buf, n2)) {
                unsupported = YES;
            }
        }
    }
    free(buf);
    fclose(fp);
    return unsupported;
}

static BOOL TC6HostAllowsTikTokCookies(NSString *host) {
    if (!host || host.length == 0) return NO;
    NSString *h = [host lowercaseString];
    return ([h isEqualToString:@"tiktok.com"] ||
            [h hasSuffix:@".tiktok.com"] ||
            [h hasSuffix:@".tiktokcdn.com"] ||
            [h hasSuffix:@".tiktokcdn-us.com"] ||
            [h hasSuffix:@".tiktokv.com"]);
}

static BOOL TC6BufferHasSingleFrameStsz(const unsigned char *buf, size_t len) {
    if (!buf || len < 16) return NO;
    for (size_t i = 0; i + 16 <= len; i++) {
        if (buf[i] == 's' && buf[i + 1] == 't' && buf[i + 2] == 's' && buf[i + 3] == 'z' &&
            buf[i + 4] == 0 && buf[i + 5] == 0 && buf[i + 6] == 0 && buf[i + 7] == 0) {
            uint32_t sampleCount = ((uint32_t)buf[i + 12] << 24) |
                                   ((uint32_t)buf[i + 13] << 16) |
                                   ((uint32_t)buf[i + 14] << 8) |
                                   ((uint32_t)buf[i + 15]);
            if (sampleCount == 1) return YES;
        }
    }
    return NO;
}

BOOL TC6MP4FileIsSingleStaticFrame(NSString *filePath) {
    if (filePath.length == 0) return NO;
    FILE *fp = fopen([filePath fileSystemRepresentation], "rb");
    if (!fp) return NO;
    if (fseek(fp, 0, SEEK_END) != 0) { fclose(fp); return NO; }
    long fsize = ftell(fp);
    if (fsize < 16384) { fclose(fp); return NO; }

    size_t scanLen = 65536;
    unsigned char *buf = (unsigned char *)malloc(scanLen);
    if (!buf) { fclose(fp); return NO; }

    BOOL singleFrame = NO;
    fseek(fp, 0, SEEK_SET);
    size_t n1 = fread(buf, 1, scanLen, fp);
    if (n1 >= 16 && TC6BufferHasSingleFrameStsz(buf, n1)) {
        singleFrame = YES;
    }
    if (!singleFrame && fsize > (long)scanLen) {
        long tailStart = fsize - (long)scanLen;
        if (fseek(fp, tailStart, SEEK_SET) == 0) {
            size_t n2 = fread(buf, 1, scanLen, fp);
            if (n2 >= 16 && TC6BufferHasSingleFrameStsz(buf, n2)) {
                singleFrame = YES;
            }
        }
    }
    free(buf);
    fclose(fp);
    return singleFrame;
}

static BOOL TC6DownloadMediaToFileSync(NSString *remoteURL,
                                       NSString *destPath,
                                       NSString *cookieHeader,
                                       BOOL isAudio,
                                       TC6DownloadToken *token,
                                       void (^progressBlock)(float frac),
                                       NSUInteger *bytesOut,
                                       NSString **errOut) {
    if (remoteURL.length == 0 || destPath.length == 0) {
        if (errOut) *errOut = @"Empty video URL";
        return NO;
    }

    NSString *partPath = [destPath stringByAppendingFormat:@".%u.part", (unsigned int)arc4random()];
    NSString *curURL = remoteURL;
    TC6Conn *conn = (TC6Conn *)calloc(1, sizeof(TC6Conn));
    if (!conn) {
        if (errOut) *errOut = @"Out of memory";
        return NO;
    }

    BOOL connected = NO;
    NSMutableData *hdrBuf = nil;
    NSUInteger sepPos = NSNotFound;
    NSInteger statusCode = 0;
    NSMutableDictionary *headers = nil;
    NSString *lastErr = @"Connect failed";

    unsigned char *tmp = (unsigned char *)malloc(8192);
    for (int hop = 0; hop < 5 && tmp != NULL; hop++) {
        if (token && token.cancelled) {
            lastErr = @"Cancelled";
            break;
        }
        NSURL *u = [NSURL URLWithString:curURL];
        if (!u || !u.host) {
            lastErr = @"Invalid URL";
            break;
        }
        BOOL useTLS = [[u.scheme lowercaseString] isEqualToString:@"https"];
        NSInteger port = u.port ? [u.port integerValue] : (useTLS ? 443 : 80);
        NSString *upPath = TC6URLPathAndQuery(u);

        NSString *openErr = nil;
        if (!TC6ConnOpen(conn, u.host, port, useTLS, 12, &openErr)) {
            lastErr = openErr ? openErr : @"TLS connect failed";
            break;
        }
        if (token) [token attachSocketFD:conn->fd];
        if (token && token.cancelled) {
            [token detachSocketFD];
            TC6ConnClose(conn);
            lastErr = @"Cancelled";
            break;
        }

        NSMutableString *outReq = [NSMutableString stringWithFormat:
            @"GET %@ HTTP/1.1\r\nHost: %@\r\nUser-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36\r\nReferer: https://www.tiktok.com/\r\nAccept: */*\r\nConnection: close\r\n",
            upPath, u.host];
        if (cookieHeader.length > 0 && TC6HostAllowsTikTokCookies(u.host)) {
            [outReq appendFormat:@"Cookie: %@\r\n", cookieHeader];
        }
        [outReq appendString:@"\r\n"];
        NSData *rd = [outReq dataUsingEncoding:NSUTF8StringEncoding];
        if (!TC6ConnWriteAll(conn, (const unsigned char *)[rd bytes], [rd length])) {
            if (token) [token detachSocketFD];
            TC6ConnClose(conn);
            lastErr = @"Request write failed";
            break;
        }

        hdrBuf = [NSMutableData dataWithCapacity:8192];
        sepPos = NSNotFound;
        while (hdrBuf.length < 32768) {
            if (token && token.cancelled) break;
            int r = TC6ConnReadSome(conn, tmp, 8192);
            if (r <= 0) break;
            [hdrBuf appendBytes:tmp length:(NSUInteger)r];
            const unsigned char *b = (const unsigned char *)[hdrBuf bytes];
            for (NSUInteger i = 0; i + 3 < hdrBuf.length; i++) {
                if (b[i] == '\r' && b[i + 1] == '\n' && b[i + 2] == '\r' && b[i + 3] == '\n') {
                    sepPos = i;
                    break;
                }
            }
            if (sepPos != NSNotFound) break;
        }
        if (sepPos == NSNotFound || (token && token.cancelled)) {
            if (token) [token detachSocketFD];
            TC6ConnClose(conn);
            lastErr = (token && token.cancelled) ? @"Cancelled" : @"Header timeout";
            break;
        }

        NSString *hs = [[NSString alloc] initWithBytes:[hdrBuf bytes] length:sepPos encoding:NSISOLatin1StringEncoding];
        NSArray *hl = [hs componentsSeparatedByString:@"\r\n"];
        statusCode = 0;
        if (hl.count > 0) {
            NSArray *sp = [[hl objectAtIndex:0] componentsSeparatedByString:@" "];
            if (sp.count >= 2) statusCode = [[sp objectAtIndex:1] integerValue];
        }
        headers = [NSMutableDictionary dictionary];
        for (NSUInteger i = 1; i < hl.count; i++) {
            NSString *line = [hl objectAtIndex:i];
            NSRange c = [line rangeOfString:@":"];
            if (c.location == NSNotFound) continue;
            NSString *k = [[line substringToIndex:c.location] lowercaseString];
            NSString *v = [[line substringFromIndex:c.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            [headers setObject:v forKey:k];
        }

        if ((statusCode == 301 || statusCode == 302 || statusCode == 303 ||
             statusCode == 307 || statusCode == 308) && [headers objectForKey:@"location"]) {
            NSString *loc = [headers objectForKey:@"location"];
            if (token) [token detachSocketFD];
            TC6ConnClose(conn);
            curURL = [[NSURL URLWithString:loc relativeToURL:u] absoluteString];
            continue;
        }

        if (statusCode != 200 && statusCode != 206) {
            if (token) [token detachSocketFD];
            TC6ConnClose(conn);
            lastErr = [NSString stringWithFormat:@"HTTP %ld", (long)statusCode];
            break;
        }

        connected = YES;
        break;
    }
    if (tmp) free(tmp);

    if (!connected || sepPos == NSNotFound) {
        free(conn);
        if (errOut) *errOut = lastErr;
        return NO;
    }

    NSUInteger expectedLen = 0;
    NSString *clStr = [headers objectForKey:@"content-length"];
    if (clStr.length > 0) {
        NSInteger clVal = [clStr integerValue];
        if (clVal > 0) expectedLen = (NSUInteger)clVal;
    }

    FILE *fp = fopen([partPath fileSystemRepresentation], "wb");
    if (!fp) {
        if (token) [token detachSocketFD];
        TC6ConnClose(conn);
        free(conn);
        if (errOut) *errOut = @"Cannot open cache file";
        return NO;
    }

    NSUInteger totalWritten = 0;
    unsigned char headSample[64];
    size_t headSampleLen = 0;
    BOOL writeOK = YES;
    BOOL headerValidated = NO;
    CFAbsoluteTime lastProgTime = 0.0;

    NSUInteger bodyStart = sepPos + 4;
    if (bodyStart < hdrBuf.length) {
        const unsigned char *b = (const unsigned char *)[hdrBuf bytes] + bodyStart;
        size_t rem = hdrBuf.length - bodyStart;
        size_t copyN = (rem < sizeof(headSample)) ? rem : sizeof(headSample);
        memcpy(headSample, b, copyN);
        headSampleLen = copyN;
        if (headSampleLen >= 16) {
            headerValidated = YES;
            if (!isAudio && !TC6BufferLooksLikeMP4(headSample, headSampleLen)) writeOK = NO;
        }
        if (writeOK && fwrite(b, 1, rem, fp) != rem) writeOK = NO;
        totalWritten += (NSUInteger)rem;
    }

    unsigned char *streamBuf = (unsigned char *)malloc(16384);
    const NSUInteger kMaxVideoBytes = 120 * 1024 * 1024;
    if (writeOK && streamBuf) {
        while (totalWritten < kMaxVideoBytes) {
            if (token && token.cancelled) {
                writeOK = NO;
                lastErr = @"Cancelled";
                break;
            }
            int r = TC6ConnReadSome(conn, streamBuf, 16384);
            if (r == 0) break;
            if (r < 0) {
                if (expectedLen > 0 && totalWritten < expectedLen) {
                    writeOK = NO;
                    lastErr = @"Stream interrupted";
                }
                break;
            }
            if (headSampleLen < sizeof(headSample)) {
                size_t need = sizeof(headSample) - headSampleLen;
                size_t take = ((size_t)r < need) ? (size_t)r : need;
                memcpy(headSample + headSampleLen, streamBuf, take);
                headSampleLen += take;
            }
            if (!headerValidated && headSampleLen >= 16) {
                headerValidated = YES;
                if (!isAudio && !TC6BufferLooksLikeMP4(headSample, headSampleLen)) {
                    writeOK = NO;
                    lastErr = @"Not an MP4 stream";
                    break;
                }
            }
            if (fwrite(streamBuf, 1, (size_t)r, fp) != (size_t)r) {
                writeOK = NO;
                lastErr = @"Disk write failed";
                break;
            }
            totalWritten += (NSUInteger)r;
            if (progressBlock && expectedLen > 0) {
                CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
                if (now - lastProgTime >= 0.12) {
                    lastProgTime = now;
                    float frac = (float)((double)totalWritten / (double)expectedLen);
                    if (frac > 0.99f) frac = 0.99f;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (!token || !token.cancelled) progressBlock(frac);
                    });
                }
            }
            if (expectedLen > 0 && totalWritten >= expectedLen) break;
        }
    }
    if (streamBuf) free(streamBuf);

    fclose(fp);
    if (token) [token detachSocketFD];
    TC6ConnClose(conn);
    free(conn);

    BOOL valid = (writeOK && !(token && token.cancelled) &&
                  totalWritten >= 2048 && (isAudio || TC6BufferLooksLikeMP4(headSample, headSampleLen)));
    if (valid && expectedLen > 0 && totalWritten + 1024 < expectedLen) {
        valid = NO;
        lastErr = @"Incomplete download";
    }
    if (valid && !isAudio && TC6MP4FileHasUnsupportedCodec([partPath fileSystemRepresentation])) {
        valid = NO;
        lastErr = @"HEVC/AV1 unsupported";
    }

    if (!valid) {
        unlink([partPath fileSystemRepresentation]);
        if (errOut) *errOut = lastErr;
        return NO;
    }

    unlink([destPath fileSystemRepresentation]);
    if (rename([partPath fileSystemRepresentation], [destPath fileSystemRepresentation]) != 0) {
        unlink([partPath fileSystemRepresentation]);
        if (errOut) *errOut = @"Rename failed";
        return NO;
    }
    if (bytesOut) *bytesOut = totalWritten;
    return YES;
}

@interface TC6VideoCache ()
@property (nonatomic, copy) NSString *cacheDir;
@property (nonatomic, strong) TC6DownloadToken *activeToken;
@property (nonatomic, copy) NSString *activeKey;
@property (nonatomic, strong) TC6DownloadToken *prefetchToken;
@property (nonatomic, copy) NSString *prefetchKey;
@property (nonatomic, strong) NSMutableArray *prefetchWaiters;
@end

@implementation TC6VideoCache

+ (TC6VideoCache *)sharedCache {
    static TC6VideoCache *sCache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sCache = [[TC6VideoCache alloc] init];
    });
    return sCache;
}

- (id)init {
    self = [super init];
    if (self) {
        self.cacheDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"tc6_vcache"];
        self.prefetchWaiters = [NSMutableArray array];
        [self prepareCacheDirectory];
    }
    return self;
}

- (void)prepareCacheDirectory {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:self.cacheDir]) {
        [fm createDirectoryAtPath:self.cacheDir withIntermediateDirectories:YES attributes:nil error:nil];
    }
    NSArray *items = [fm contentsOfDirectoryAtPath:self.cacheDir error:nil];
    for (NSString *name in items) {
        if ([name hasSuffix:@".part"]) {
            [fm removeItemAtPath:[self.cacheDir stringByAppendingPathComponent:name] error:nil];
        }
    }
}

- (NSString *)filePathForKey:(NSString *)cacheKey isAudio:(BOOL)isAudio {
    NSString *safe = TC6SanitizeCacheKey(cacheKey);
    return [self.cacheDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@_%@.%@",
            isAudio ? @"a" : @"v", safe, isAudio ? @"mp3" : @"mp4"]];
}

- (NSURL *)cachedFileURLForKey:(NSString *)cacheKey isAudio:(BOOL)isAudio {
    if (cacheKey.length == 0) return nil;
    NSString *path = [self filePathForKey:cacheKey isAudio:isAudio];
    struct stat st;
    if (stat([path fileSystemRepresentation], &st) == 0 && st.st_size >= 2048) {
        return [NSURL fileURLWithPath:path];
    }
    return nil;
}

- (void)removeCachedFileForKey:(NSString *)cacheKey isAudio:(BOOL)isAudio {
    if (cacheKey.length == 0) return;
    NSString *path = [self filePathForKey:cacheKey isAudio:isAudio];
    unlink([path fileSystemRepresentation]);
}

- (void)cancelActiveAndPrefetch {
    if (self.activeToken) {
        [self.activeToken cancel];
        self.activeToken = nil;
        self.activeKey = nil;
    }
    if (self.prefetchToken) {
        [self.prefetchToken cancel];
        self.prefetchToken = nil;
        self.prefetchKey = nil;
        [self.prefetchWaiters removeAllObjects];
    }
}

- (TC6DownloadToken *)fetchMediaKey:(NSString *)cacheKey
                                url:(NSString *)remoteURL
                       cookieHeader:(NSString *)cookieHeader
                            isAudio:(BOOL)isAudio
                           progress:(void (^)(float fraction))progress
                         completion:(void (^)(NSURL *localFileURL, NSString *errorMsg))completion {
    NSURL *existing = [self cachedFileURLForKey:cacheKey isAudio:isAudio];
    if (existing) {
        if (completion) completion(existing, nil);
        return nil;
    }

    // Cancel old active download immediately
    if (self.activeToken) {
        [self.activeToken cancel];
        self.activeToken = nil;
        self.activeKey = nil;
    }

    // Reuse in-flight prefetch if user just swiped onto the video we were already prefetching!
    if (!isAudio && self.prefetchToken && !self.prefetchToken.cancelled && [self.prefetchKey isEqualToString:cacheKey]) {
        TC6DownloadToken *tok = self.prefetchToken;
        if (completion) [self.prefetchWaiters addObject:[completion copy]];
        self.activeToken = tok;
        self.activeKey = cacheKey;
        return tok;
    }

    // Otherwise cancel stale prefetch so 100% of CPU & Wi-Fi goes to the active video
    if (self.prefetchToken) {
        [self.prefetchToken cancel];
        self.prefetchToken = nil;
        self.prefetchKey = nil;
        [self.prefetchWaiters removeAllObjects];
    }

    TC6DownloadToken *tok = [[TC6DownloadToken alloc] init];
    self.activeToken = tok;
    self.activeKey = cacheKey;
    NSString *destPath = [self filePathForKey:cacheKey isAudio:isAudio];
    NSString *urlCopy = [remoteURL copy];
    NSString *cookieCopy = [cookieHeader copy];

    __weak TC6VideoCache *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        NSString *err = nil;
        NSUInteger bytes = 0;
        BOOL ok = TC6DownloadMediaToFileSync(urlCopy, destPath, cookieCopy, isAudio, tok, progress, &bytes, &err);
        dispatch_async(dispatch_get_main_queue(), ^{
            TC6VideoCache *strongSelf = weakSelf;
            if (strongSelf && strongSelf.activeToken == tok) {
                strongSelf.activeToken = nil;
                strongSelf.activeKey = nil;
            }
            if (tok.cancelled) return;
            if (ok) {
                if (completion) completion([NSURL fileURLWithPath:destPath], nil);
            } else {
                if (completion) completion(nil, err ? err : @"Download failed");
            }
        });
    });
    return tok;
}

- (void)prefetchVideoKey:(NSString *)cacheKey url:(NSString *)remoteURL cookieHeader:(NSString *)cookieHeader {
    if (cacheKey.length == 0 || remoteURL.length == 0) return;
    if ([self cachedFileURLForKey:cacheKey isAudio:NO]) return;
    if (self.activeToken && !self.activeToken.cancelled) return;
    if (self.prefetchToken && !self.prefetchToken.cancelled && [self.prefetchKey isEqualToString:cacheKey]) return;

    if (self.prefetchToken) {
        [self.prefetchToken cancel];
        self.prefetchToken = nil;
        self.prefetchKey = nil;
        [self.prefetchWaiters removeAllObjects];
    }

    TC6DownloadToken *tok = [[TC6DownloadToken alloc] init];
    self.prefetchToken = tok;
    self.prefetchKey = cacheKey;
    NSString *destPath = [self filePathForKey:cacheKey isAudio:NO];
    NSString *urlCopy = [remoteURL copy];
    NSString *cookieCopy = [cookieHeader copy];

    __weak TC6VideoCache *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSString *err = nil;
        NSUInteger bytes = 0;
        BOOL ok = TC6DownloadMediaToFileSync(urlCopy, destPath, cookieCopy, NO, tok, nil, &bytes, &err);
        dispatch_async(dispatch_get_main_queue(), ^{
            TC6VideoCache *strongSelf = weakSelf;
            if (!strongSelf) return;
            NSArray *waiters = nil;
            if (strongSelf.prefetchToken == tok) {
                waiters = [strongSelf.prefetchWaiters copy];
                [strongSelf.prefetchWaiters removeAllObjects];
                strongSelf.prefetchToken = nil;
                strongSelf.prefetchKey = nil;
            }
            if (strongSelf.activeToken == tok) {
                strongSelf.activeToken = nil;
                strongSelf.activeKey = nil;
            }
            if (tok.cancelled) return;
            NSURL *fileURL = ok ? [NSURL fileURLWithPath:destPath] : nil;
            for (void (^cb)(NSURL *, NSString *) in waiters) {
                cb(fileURL, ok ? nil : (err ? err : @"Prefetch failed"));
            }
        });
    });
}

- (void)pruneCacheKeepingKeys:(NSSet *)keepKeys {
    NSMutableSet *keepFiles = [NSMutableSet set];
    for (NSString *k in keepKeys) {
        [keepFiles addObject:[[self filePathForKey:k isAudio:NO] lastPathComponent]];
        [keepFiles addObject:[[self filePathForKey:k isAudio:YES] lastPathComponent]];
    }
    NSString *dir = [self.cacheDir copy];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0), ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray *names = [fm contentsOfDirectoryAtPath:dir error:nil];
        NSMutableArray *candidates = [NSMutableArray array];
        for (NSString *n in names) {
            if (![n hasSuffix:@".mp4"] && ![n hasSuffix:@".mp3"]) continue;
            if ([keepFiles containsObject:n]) continue;
            NSString *full = [dir stringByAppendingPathComponent:n];
            NSDictionary *attrs = [fm attributesOfItemAtPath:full error:nil];
            NSDate *mod = [attrs objectForKey:NSFileModificationDate];
            [candidates addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                full, @"path",
                mod ? mod : [NSDate distantPast], @"date",
                nil]];
        }
        if (candidates.count <= 6) return;
        [candidates sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [[b objectForKey:@"date"] compare:[a objectForKey:@"date"]];
        }];
        for (NSUInteger i = 6; i < candidates.count; i++) {
            NSString *p = [[candidates objectAtIndex:i] objectForKey:@"path"];
            unlink([p fileSystemRepresentation]);
        }
    });
}

- (BOOL)downloadSyncForTestURL:(NSString *)remoteURL
                      bytesOut:(NSUInteger *)bytesOut
                         msOut:(NSInteger *)msOut
                        errOut:(NSString **)errOut {
    NSString *testPath = [self.cacheDir stringByAppendingPathComponent:@"_pipeline_test.mp4"];
    CFAbsoluteTime t0 = CFAbsoluteTimeGetCurrent();
    BOOL ok = TC6DownloadMediaToFileSync(remoteURL, testPath, nil, NO, nil, nil, bytesOut, errOut);
    CFAbsoluteTime dt = CFAbsoluteTimeGetCurrent() - t0;
    if (msOut) *msOut = (NSInteger)(dt * 1000.0);
    unlink([testPath fileSystemRepresentation]);
    return ok;
}

@end

// ============================================================================
// Live FLV (H.264 + AAC) -> MPEG-TS / HLS Remuxer (Zero Transcoding, iOS 6 AVPlayer Native!)
// ============================================================================
static uint32_t TC6MPEG2CRC32(const unsigned char *data, size_t len) {
    uint32_t crc = 0xFFFFFFFFU;
    for (size_t i = 0; i < len; i++) {
        crc ^= ((uint32_t)data[i] << 24);
        for (int b = 0; b < 8; b++) {
            if (crc & 0x80000000U) crc = (crc << 1) ^ 0x04C11DB7U;
            else crc <<= 1;
        }
    }
    return crc;
}

static void TC6WritePTS(unsigned char *dst, uint8_t prefixNibble, uint64_t ts90) {
    uint64_t t = ts90 & 0x1FFFFFFFFULL;
    dst[0] = (unsigned char)((prefixNibble << 4) | (((t >> 30) & 0x07) << 1) | 0x01);
    dst[1] = (unsigned char)((t >> 22) & 0xFF);
    dst[2] = (unsigned char)((((t >> 15) & 0x7F) << 1) | 0x01);
    dst[3] = (unsigned char)((t >> 7) & 0xFF);
    dst[4] = (unsigned char)(((t & 0x7F) << 1) | 0x01);
}

static void TC6AppendTSPAT(NSMutableData *tsOut, uint8_t *ccPat) {
    unsigned char pkt[188];
    memset(pkt, 0xFF, sizeof(pkt));
    pkt[0] = 0x47;
    pkt[1] = 0x40; // PUSI=1, PID=0x0000
    pkt[2] = 0x00;
    pkt[3] = (unsigned char)(0x10 | ((*ccPat)++ & 0x0F));
    pkt[4] = 0x00; // pointer_field
    unsigned char sec[16];
    sec[0] = 0x00; // table_id PAT
    sec[1] = 0xB0;
    sec[2] = 0x0D; // section_length = 13
    sec[3] = 0x00; sec[4] = 0x01; // transport_stream_id = 1
    sec[5] = 0xC1; // version 0, current_next=1
    sec[6] = 0x00; // section_number
    sec[7] = 0x00; // last_section_number
    sec[8] = 0x00; sec[9] = 0x01; // program_number = 1
    sec[10] = 0xF0; sec[11] = 0x00; // PMT PID = 0x1000
    uint32_t crc = TC6MPEG2CRC32(sec, 12);
    sec[12] = (unsigned char)((crc >> 24) & 0xFF);
    sec[13] = (unsigned char)((crc >> 16) & 0xFF);
    sec[14] = (unsigned char)((crc >> 8) & 0xFF);
    sec[15] = (unsigned char)(crc & 0xFF);
    memcpy(pkt + 5, sec, 16);
    [tsOut appendBytes:pkt length:188];
}

static void TC6AppendTSPMT(NSMutableData *tsOut, uint8_t *ccPmt) {
    unsigned char pkt[188];
    memset(pkt, 0xFF, sizeof(pkt));
    pkt[0] = 0x47;
    pkt[1] = 0x50; // PUSI=1, PID=0x1000
    pkt[2] = 0x00;
    pkt[3] = (unsigned char)(0x10 | ((*ccPmt)++ & 0x0F));
    pkt[4] = 0x00; // pointer_field
    unsigned char sec[26];
    sec[0] = 0x02; // table_id PMT
    sec[1] = 0xB0;
    sec[2] = 0x17; // section_length = 23
    sec[3] = 0x00; sec[4] = 0x01; // program_number = 1
    sec[5] = 0xC1; // version 0, current_next=1
    sec[6] = 0x00; sec[7] = 0x00;
    sec[8] = 0xE1; sec[9] = 0x00; // PCR PID = 0x0100
    sec[10] = 0xF0; sec[11] = 0x00; // program_info_length = 0
    // Stream 1: H.264 (0x1B) on PID 0x0100
    sec[12] = 0x1B; sec[13] = 0xE1; sec[14] = 0x00; sec[15] = 0xF0; sec[16] = 0x00;
    // Stream 2: AAC ADTS (0x0F) on PID 0x0101
    sec[17] = 0x0F; sec[18] = 0xE1; sec[19] = 0x01; sec[20] = 0xF0; sec[21] = 0x00;
    uint32_t crc = TC6MPEG2CRC32(sec, 22);
    sec[22] = (unsigned char)((crc >> 24) & 0xFF);
    sec[23] = (unsigned char)((crc >> 16) & 0xFF);
    sec[24] = (unsigned char)((crc >> 8) & 0xFF);
    sec[25] = (unsigned char)(crc & 0xFF);
    memcpy(pkt + 5, sec, 26);
    [tsOut appendBytes:pkt length:188];
}

static void TC6AppendTSPES(NSMutableData *tsOut,
                           uint16_t pid,
                           uint8_t *cc,
                           const unsigned char *pes,
                           size_t pesLen,
                           BOOL includePCR,
                           BOOL randomAccess,
                           uint64_t pcrBase90) {
    size_t offset = 0;
    BOOL first = YES;
    while (offset < pesLen) {
        unsigned char pkt[188];
        size_t rem = pesLen - offset;
        pkt[0] = 0x47;
        pkt[1] = (unsigned char)((first ? 0x40 : 0x00) | ((pid >> 8) & 0x1F));
        pkt[2] = (unsigned char)(pid & 0xFF);

        BOOL needPCR = (first && includePCR);
        size_t maxPayloadNoAdapt = 184;
        size_t adaptBytes = 0; // total adaptation field bytes including length byte

        if (needPCR) {
            adaptBytes = 8; // 1 len + 1 flags + 6 PCR
            if (rem < (184 - adaptBytes)) {
                adaptBytes = 184 - rem;
            }
        } else if (rem < maxPayloadNoAdapt) {
            adaptBytes = maxPayloadNoAdapt - rem;
        }

        if (adaptBytes > 0) {
            pkt[3] = (unsigned char)(0x30 | ((*cc)++ & 0x0F));
            size_t afLen = adaptBytes - 1;
            pkt[4] = (unsigned char)afLen;
            if (afLen > 0) {
                memset(pkt + 5, 0xFF, afLen);
                uint8_t flags = 0x00;
                if (first && randomAccess) flags |= 0x40;
                if (needPCR && afLen >= 7) {
                    flags |= 0x10;
                    uint64_t base = pcrBase90 & 0x1FFFFFFFFULL;
                    pkt[6] = (unsigned char)((base >> 25) & 0xFF);
                    pkt[7] = (unsigned char)((base >> 17) & 0xFF);
                    pkt[8] = (unsigned char)((base >> 9) & 0xFF);
                    pkt[9] = (unsigned char)((base >> 1) & 0xFF);
                    pkt[10] = (unsigned char)(((base & 0x01) << 7) | 0x7E);
                    pkt[11] = 0x00;
                }
                pkt[5] = flags;
            }
            size_t toCopy = 184 - adaptBytes;
            if (toCopy > rem) toCopy = rem;
            memcpy(pkt + 4 + adaptBytes, pes + offset, toCopy);
            offset += toCopy;
        } else {
            pkt[3] = (unsigned char)(0x10 | ((*cc)++ & 0x0F));
            memcpy(pkt + 4, pes + offset, 184);
            offset += 184;
        }
        [tsOut appendBytes:pkt length:188];
        first = NO;
    }
}

typedef struct {
    TC6Conn *conn;
    BOOL chunked;
    size_t chunkRemaining;
    BOOL eof;
    unsigned char *buf;
    size_t bufCap;
    size_t bufPos;
    size_t bufLen;
} TC6LiveByteReader;

static BOOL TC6LiveReaderFillRaw(TC6LiveByteReader *r, TC6DownloadToken *token) {
    if (r->eof || !r->conn || (token && token.cancelled)) { r->eof = YES; return NO; }
    if (r->bufPos > 0 && r->bufPos < r->bufLen) {
        memmove(r->buf, r->buf + r->bufPos, r->bufLen - r->bufPos);
        r->bufLen -= r->bufPos;
        r->bufPos = 0;
    } else if (r->bufPos >= r->bufLen) {
        r->bufPos = 0;
        r->bufLen = 0;
    }
    if (r->bufLen >= r->bufCap) return YES;
    int n = TC6ConnReadSome(r->conn, r->buf + r->bufLen, r->bufCap - r->bufLen);
    if (n <= 0) { r->eof = YES; return NO; }
    r->bufLen += (size_t)n;
    return YES;
}

static BOOL TC6LiveReaderReadRawBytes(TC6LiveByteReader *r, TC6DownloadToken *token, unsigned char *dst, size_t need) {
    size_t got = 0;
    while (got < need) {
        if (token && token.cancelled) return NO;
        size_t avail = r->bufLen - r->bufPos;
        if (avail == 0) {
            if (!TC6LiveReaderFillRaw(r, token)) return NO;
            avail = r->bufLen - r->bufPos;
            if (avail == 0) return NO;
        }
        size_t take = (need - got < avail) ? (need - got) : avail;
        if (dst) memcpy(dst + got, r->buf + r->bufPos, take);
        r->bufPos += take;
        got += take;
    }
    return YES;
}

static BOOL TC6LiveReaderReadLine(TC6LiveByteReader *r, TC6DownloadToken *token, char *lineBuf, size_t maxLen) {
    size_t idx = 0;
    unsigned char ch = 0;
    while (idx + 1 < maxLen) {
        if (!TC6LiveReaderReadRawBytes(r, token, &ch, 1)) return NO;
        if (ch == '\n') {
            if (idx > 0 && lineBuf[idx - 1] == '\r') idx--;
            lineBuf[idx] = '\0';
            return YES;
        }
        lineBuf[idx++] = (char)ch;
    }
    lineBuf[idx] = '\0';
    return YES;
}

static BOOL TC6LiveReaderReadExact(TC6LiveByteReader *r, TC6DownloadToken *token, unsigned char *dst, size_t need) {
    if (!r->chunked) return TC6LiveReaderReadRawBytes(r, token, dst, need);
    size_t got = 0;
    while (got < need) {
        if (token && token.cancelled) return NO;
        if (r->chunkRemaining == 0) {
            char line[64];
            if (!TC6LiveReaderReadLine(r, token, line, sizeof(line))) return NO;
            while (line[0] == '\0') {
                if (!TC6LiveReaderReadLine(r, token, line, sizeof(line))) return NO;
            }
            unsigned long csz = strtoul(line, NULL, 16);
            if (csz == 0) { r->eof = YES; return NO; }
            r->chunkRemaining = (size_t)csz;
        }
        size_t take = (need - got < r->chunkRemaining) ? (need - got) : r->chunkRemaining;
        if (!TC6LiveReaderReadRawBytes(r, token, dst ? (dst + got) : NULL, take)) return NO;
        got += take;
        r->chunkRemaining -= take;
        if (r->chunkRemaining == 0) {
            unsigned char crlf[2];
            TC6LiveReaderReadRawBytes(r, token, crlf, 2);
        }
    }
    return YES;
}

static void TC6FlushAudioBatch(NSMutableData *audioBatch,
                               uint32_t *audioBatchFrames,
                               uint64_t audioBatchPts90,
                               NSMutableData *pesScratch,
                               NSMutableData *curSeg,
                               uint8_t *ccAud) {
    if (!audioBatch || audioBatch.length == 0) return;
    size_t adtsTotal = audioBatch.length;
    size_t pesPayloadLen = 8 + adtsTotal;
    if (pesPayloadLen <= 65535) {
        [pesScratch setLength:0];
        unsigned char pesHdr[14];
        pesHdr[0] = 0x00; pesHdr[1] = 0x00; pesHdr[2] = 0x01; pesHdr[3] = 0xC0;
        pesHdr[4] = (unsigned char)((pesPayloadLen >> 8) & 0xFF);
        pesHdr[5] = (unsigned char)(pesPayloadLen & 0xFF);
        pesHdr[6] = 0x80; pesHdr[7] = 0x80; // PTS only
        pesHdr[8] = 0x05;
        TC6WritePTS(pesHdr + 9, 0x02, audioBatchPts90);
        [pesScratch appendBytes:pesHdr length:14];
        [pesScratch appendData:audioBatch];
        TC6AppendTSPES(curSeg, 0x0101, ccAud,
                       (const unsigned char *)[pesScratch bytes], [pesScratch length],
                       NO, NO, 0);
    }
    [audioBatch setLength:0];
    if (audioBatchFrames) *audioBatchFrames = 0;
}

@interface TC6LiveSegment : NSObject
@property (nonatomic, assign) NSUInteger seq;
@property (nonatomic, assign) uint32_t durationMs;
@property (nonatomic, strong) NSData *data;
@end
@implementation TC6LiveSegment
@end

@interface TC6LiveRemuxSession : NSObject
@property (nonatomic, copy) NSString *sessionKey;
@property (nonatomic, copy) NSString *flvURL;
@property (nonatomic, strong) TC6DownloadToken *token;
@property (nonatomic, strong) NSCondition *cond;
@property (nonatomic, strong) NSMutableArray *segments; // TC6LiveSegment (last 6)
@property (nonatomic, assign) NSUInteger nextSeq;
@property (nonatomic, assign) BOOL ended;
@end

@implementation TC6LiveRemuxSession

- (id)initWithKey:(NSString *)key flvURL:(NSString *)flvURL {
    self = [super init];
    if (self) {
        self.sessionKey = key;
        self.flvURL = flvURL;
        self.token = [[TC6DownloadToken alloc] init];
        self.cond = [[NSCondition alloc] init];
        self.segments = [NSMutableArray array];
        self.nextSeq = 1;
    }
    return self;
}

- (void)stop {
    [self.token cancel];
    [self.cond lock];
    self.ended = YES;
    [self.cond broadcast];
    [self.cond unlock];
}

- (void)startRemuxLoop {
    __weak TC6LiveRemuxSession *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [weakSelf runLoop];
    });
}

- (void)pushCompletedSegment:(NSMutableData *)segData durationMs:(uint32_t)durMs {
    if (!segData || segData.length < 376) return;
    if (durMs < 200) durMs = 2000;
    if (durMs > 10000) durMs = 4000;
    TC6LiveSegment *seg = [[TC6LiveSegment alloc] init];
    [self.cond lock];
    seg.seq = self.nextSeq++;
    seg.durationMs = durMs;
    seg.data = [NSData dataWithData:segData];
    [self.segments addObject:seg];
    while (self.segments.count > 8) {
        [self.segments removeObjectAtIndex:0];
    }
    [self.cond broadcast];
    [self.cond unlock];
}

- (NSString *)buildPlaylistWaitingIfNeeded {
    [self.cond lock];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10.5];
    while (self.segments.count < 2 && !self.ended && !self.token.cancelled) {
        if (![self.cond waitUntilDate:deadline]) break;
        if (self.segments.count >= 1 && [deadline timeIntervalSinceNow] < 2.5) break;
    }
    NSArray *snap = [self.segments copy];
    BOOL isEnded = self.ended;
    [self.cond unlock];

    if (snap.count == 0) return nil;
    uint32_t maxDurSec = 5;
    for (TC6LiveSegment *s in snap) {
        uint32_t sec = (s.durationMs + 999) / 1000;
        if (sec > maxDurSec) maxDurSec = sec;
    }
    TC6LiveSegment *first = [snap objectAtIndex:0];
    NSMutableString *m3u8 = [NSMutableString stringWithFormat:
        @"#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:%u\n#EXT-X-MEDIA-SEQUENCE:%lu\n",
        (unsigned int)maxDurSec, (unsigned long)first.seq];
    for (TC6LiveSegment *s in snap) {
        uint32_t sec = s.durationMs / 1000;
        uint32_t ms = s.durationMs % 1000;
        [m3u8 appendFormat:@"#EXTINF:%u.%03u,\nseg_%lu.ts\n", (unsigned int)sec, (unsigned int)ms, (unsigned long)s.seq];
    }
    if (isEnded) [m3u8 appendString:@"#EXT-X-ENDLIST\n"];
    return m3u8;
}

- (NSData *)segmentDataForSeq:(NSUInteger)seq {
    NSData *found = nil;
    [self.cond lock];
    for (TC6LiveSegment *s in self.segments) {
        if (s.seq == seq) {
            found = s.data;
            break;
        }
    }
    [self.cond unlock];
    return found;
}

- (void)runLoop {
    TC6Conn *up = (TC6Conn *)calloc(1, sizeof(TC6Conn));
    if (!up) { [self stop]; return; }

    NSString *curURL = self.flvURL;
    BOOL connected = NO;
    BOOL isChunked = NO;
    NSMutableData *hdrBuf = nil;
    NSUInteger sepPos = NSNotFound;
    unsigned char *tmp = (unsigned char *)malloc(4096);

    for (int hop = 0; hop < 5 && tmp && !self.token.cancelled; hop++) {
        NSURL *u = [NSURL URLWithString:curURL];
        if (!u || !u.host) break;
        BOOL useTLS = [[u.scheme lowercaseString] isEqualToString:@"https"];
        NSInteger port = u.port ? [u.port integerValue] : (useTLS ? 443 : 80);
        NSString *upPath = TC6URLPathAndQuery(u);

        if (!TC6ConnOpen(up, u.host, port, useTLS, 12, NULL)) break;
        [self.token attachSocketFD:up->fd];
        if (self.token.cancelled) { [self.token detachSocketFD]; TC6ConnClose(up); break; }

        NSString *req = [NSString stringWithFormat:
            @"GET %@ HTTP/1.1\r\nHost: %@\r\nUser-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36\r\nReferer: https://www.tiktok.com/\r\nAccept: */*\r\nConnection: close\r\n\r\n",
            upPath, u.host];
        NSData *rd = [req dataUsingEncoding:NSUTF8StringEncoding];
        if (!TC6ConnWriteAll(up, (const unsigned char *)[rd bytes], [rd length])) {
            [self.token detachSocketFD];
            TC6ConnClose(up);
            break;
        }

        hdrBuf = [NSMutableData dataWithCapacity:4096];
        sepPos = NSNotFound;
        while (hdrBuf.length < 16384 && !self.token.cancelled) {
            int r = TC6ConnReadSome(up, tmp, 4096);
            if (r <= 0) break;
            [hdrBuf appendBytes:tmp length:(NSUInteger)r];
            const unsigned char *b = (const unsigned char *)[hdrBuf bytes];
            for (NSUInteger i = 0; i + 3 < hdrBuf.length; i++) {
                if (b[i] == '\r' && b[i + 1] == '\n' && b[i + 2] == '\r' && b[i + 3] == '\n') {
                    sepPos = i;
                    break;
                }
            }
            if (sepPos != NSNotFound) break;
        }
        if (sepPos == NSNotFound || self.token.cancelled) {
            [self.token detachSocketFD];
            TC6ConnClose(up);
            break;
        }

        NSString *hs = [[NSString alloc] initWithBytes:[hdrBuf bytes] length:sepPos encoding:NSISOLatin1StringEncoding];
        NSArray *hl = [hs componentsSeparatedByString:@"\r\n"];
        NSInteger statusCode = 0;
        if (hl.count > 0) {
            NSArray *sp = [[hl objectAtIndex:0] componentsSeparatedByString:@" "];
            if (sp.count >= 2) statusCode = [[sp objectAtIndex:1] integerValue];
        }
        NSString *loc = nil;
        isChunked = NO;
        for (NSUInteger i = 1; i < hl.count; i++) {
            NSString *line = [hl objectAtIndex:i];
            NSString *low = [line lowercaseString];
            if ([low hasPrefix:@"location:"]) {
                loc = [[line substringFromIndex:9] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            } else if ([low hasPrefix:@"transfer-encoding:"] && [low rangeOfString:@"chunked"].location != NSNotFound) {
                isChunked = YES;
            }
        }
        if ((statusCode == 301 || statusCode == 302 || statusCode == 307 || statusCode == 308) && loc.length > 0) {
            [self.token detachSocketFD];
            TC6ConnClose(up);
            curURL = [[NSURL URLWithString:loc relativeToURL:u] absoluteString];
            continue;
        }
        if (statusCode != 200) {
            [self.token detachSocketFD];
            TC6ConnClose(up);
            break;
        }
        connected = YES;
        break;
    }
    if (tmp) free(tmp);

    if (!connected || sepPos == NSNotFound || self.token.cancelled) {
        free(up);
        [self stop];
        return;
    }

    TC6LiveByteReader reader;
    memset(&reader, 0, sizeof(reader));
    reader.conn = up;
    reader.chunked = isChunked;
    reader.bufCap = 32768;
    reader.buf = (unsigned char *)malloc(reader.bufCap);

    NSUInteger leftover = hdrBuf.length - (sepPos + 4);
    if (leftover > 0 && reader.buf) {
        size_t copyN = (leftover <= reader.bufCap) ? leftover : reader.bufCap;
        memcpy(reader.buf, (const unsigned char *)[hdrBuf bytes] + sepPos + 4, copyN);
        reader.bufLen = copyN;
    }

    unsigned char flvHdr[13];
    BOOL flvOK = (reader.buf != NULL) && TC6LiveReaderReadExact(&reader, self.token, flvHdr, 13) &&
                 flvHdr[0] == 'F' && flvHdr[1] == 'L' && flvHdr[2] == 'V';

    NSMutableData *spsPpsAnnexB = nil;
    uint8_t nalLenSize = 4;
    BOOL hasAACConfig = NO;
    uint8_t aacProfile = 1; // AAC-LC
    uint8_t aacFreqIdx = 4; // 44100 Hz
    uint8_t aacChanCfg = 2; // Stereo

    uint8_t ccPat = 0, ccPmt = 0, ccVid = 0, ccAud = 0;
    BOOL hasBaseTs = NO;
    uint32_t baseTsMs = 0;
    BOOL segOpen = NO;
    uint32_t segStartMs = 0;
    uint32_t lastTsMs = 0;
    NSMutableData *curSeg = [NSMutableData dataWithCapacity:512 * 1024];

    unsigned char *tagBuf = (unsigned char *)malloc(512 * 1024);
    size_t tagBufCap = 512 * 1024;
    NSMutableData *pesScratch = [NSMutableData dataWithCapacity:256 * 1024];

    // Sample-accurate AAC PTS + 6-frame PES batching (eliminates iOS 6 CoreAudio HLS stutter!)
    static const uint32_t kTC6AACRates[13] = {
        96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350
    };
    BOOL hasAudioClock = NO;
    uint64_t audioBasePts90 = 0;
    uint64_t audioSampleCount = 0;
    NSMutableData *audioBatch = [NSMutableData dataWithCapacity:8192];
    uint32_t audioBatchFrames = 0;
    uint64_t audioBatchPts90 = 0;

    while (flvOK && !self.token.cancelled && tagBuf) {
        unsigned char th[11];
        if (!TC6LiveReaderReadExact(&reader, self.token, th, 11)) break;
        uint8_t tagType = th[0];
        uint32_t dataSize = ((uint32_t)th[1] << 16) | ((uint32_t)th[2] << 8) | (uint32_t)th[3];
        uint32_t tsMs = ((uint32_t)th[7] << 24) | ((uint32_t)th[4] << 16) | ((uint32_t)th[5] << 8) | (uint32_t)th[6];

        if (dataSize > 4 * 1024 * 1024) break; // guard against corrupt stream
        if (dataSize > tagBufCap) {
            unsigned char *nb = (unsigned char *)realloc(tagBuf, dataSize + 1024);
            if (!nb) break;
            tagBuf = nb;
            tagBufCap = dataSize + 1024;
        }
        if (dataSize > 0 && !TC6LiveReaderReadExact(&reader, self.token, tagBuf, dataSize)) break;
        unsigned char prevSz[4];
        if (!TC6LiveReaderReadExact(&reader, self.token, prevSz, 4)) break;

        if (tagType == 9 && dataSize >= 5) {
            uint8_t frameType = (tagBuf[0] >> 4) & 0x0F;
            uint8_t codecId = tagBuf[0] & 0x0F;
            uint8_t avcPktType = tagBuf[1];
            if (codecId != 7) continue; // H.264 AVC only

            if (avcPktType == 0 && dataSize >= 12) {
                // AVCDecoderConfigurationRecord
                const unsigned char *cfg = tagBuf + 5;
                size_t cfgLen = dataSize - 5;
                nalLenSize = (uint8_t)((cfg[4] & 0x03) + 1);
                if (nalLenSize == 0 || nalLenSize > 4) nalLenSize = 4;
                NSMutableData *sp = [NSMutableData dataWithCapacity:128];
                static const unsigned char sc[4] = {0x00, 0x00, 0x00, 0x01};
                size_t p = 6;
                uint8_t numSPS = cfg[5] & 0x1F;
                for (uint8_t i = 0; i < numSPS && p + 2 <= cfgLen; i++) {
                    uint16_t l = (uint16_t)(((uint16_t)cfg[p] << 8) | cfg[p + 1]);
                    p += 2;
                    if (p + l <= cfgLen) {
                        [sp appendBytes:sc length:4];
                        [sp appendBytes:cfg + p length:l];
                    }
                    p += l;
                }
                if (p < cfgLen) {
                    uint8_t numPPS = cfg[p++];
                    for (uint8_t i = 0; i < numPPS && p + 2 <= cfgLen; i++) {
                        uint16_t l = (uint16_t)(((uint16_t)cfg[p] << 8) | cfg[p + 1]);
                        p += 2;
                        if (p + l <= cfgLen) {
                            [sp appendBytes:sc length:4];
                            [sp appendBytes:cfg + p length:l];
                        }
                        p += l;
                    }
                }
                if (sp.length > 0) spsPpsAnnexB = sp;
                continue;
            }
            if (avcPktType != 1 || !spsPpsAnnexB) continue;

            BOOL isKey = (frameType == 1);
            if (!hasBaseTs) {
                if (!isKey) continue; // Wait for first keyframe to start cleanly
                hasBaseTs = YES;
                baseTsMs = tsMs;
            }
            uint32_t relMs = (tsMs >= baseTsMs) ? (tsMs - baseTsMs) : 0;
            lastTsMs = relMs;

            if (!segOpen) {
                if (!isKey) continue;
                [curSeg setLength:0];
                TC6AppendTSPAT(curSeg, &ccPat);
                TC6AppendTSPMT(curSeg, &ccPmt);
                segStartMs = relMs;
                segOpen = YES;
            } else if (isKey && relMs >= segStartMs + 3400) {
                TC6FlushAudioBatch(audioBatch, &audioBatchFrames, audioBatchPts90, pesScratch, curSeg, &ccAud);
                [self pushCompletedSegment:curSeg durationMs:(relMs - segStartMs)];
                [curSeg setLength:0];
                TC6AppendTSPAT(curSeg, &ccPat);
                TC6AppendTSPMT(curSeg, &ccPmt);
                segStartMs = relMs;
            }

            int32_t ctsMs = ((int32_t)tagBuf[2] << 16) | ((int32_t)tagBuf[3] << 8) | (int32_t)tagBuf[4];
            if (ctsMs & 0x00800000) ctsMs |= (int32_t)0xFF000000;
            uint64_t dts90 = ((uint64_t)relMs * 90ULL) + 90000ULL; // +1s offset avoids negative PTS
            int64_t ptsSigned = (int64_t)dts90 + ((int64_t)ctsMs * 90LL);
            uint64_t pts90 = (ptsSigned > 0) ? (uint64_t)ptsSigned : dts90;

            [pesScratch setLength:0];
            unsigned char pesHdr[19];
            pesHdr[0] = 0x00; pesHdr[1] = 0x00; pesHdr[2] = 0x01; pesHdr[3] = 0xE0;
            pesHdr[4] = 0x00; pesHdr[5] = 0x00; // unbounded video PES length
            pesHdr[6] = 0x80; pesHdr[7] = 0xC0; // PTS + DTS
            pesHdr[8] = 0x0A;
            TC6WritePTS(pesHdr + 9, 0x03, pts90);
            TC6WritePTS(pesHdr + 14, 0x01, dts90);
            [pesScratch appendBytes:pesHdr length:19];

            static const unsigned char aud[6] = {0x00, 0x00, 0x00, 0x01, 0x09, 0xF0};
            [pesScratch appendBytes:aud length:6];
            if (isKey) {
                [pesScratch appendData:spsPpsAnnexB];
            }

            static const unsigned char sc[4] = {0x00, 0x00, 0x00, 0x01};
            size_t p = 5;
            while (p + nalLenSize <= dataSize) {
                uint32_t nlen = 0;
                for (uint8_t k = 0; k < nalLenSize; k++) {
                    nlen = (nlen << 8) | tagBuf[p + k];
                }
                p += nalLenSize;
                if (nlen == 0 || p + nlen > dataSize) break;
                uint8_t ntype = tagBuf[p] & 0x1F;
                if (ntype != 9 && !(isKey && (ntype == 7 || ntype == 8))) {
                    [pesScratch appendBytes:sc length:4];
                    [pesScratch appendBytes:tagBuf + p length:nlen];
                }
                p += nlen;
            }

            TC6AppendTSPES(curSeg, 0x0100, &ccVid,
                           (const unsigned char *)[pesScratch bytes], [pesScratch length],
                           isKey, isKey, dts90);
        } else if (tagType == 8 && dataSize >= 2) {
            uint8_t soundFmt = (tagBuf[0] >> 4) & 0x0F;
            uint8_t aacPktType = tagBuf[1];
            if (soundFmt != 10) continue; // AAC only

            if (aacPktType == 0 && dataSize >= 4) {
                uint8_t aot = (tagBuf[2] >> 3) & 0x1F;
                uint8_t sfi = (uint8_t)(((tagBuf[2] & 0x07) << 1) | ((tagBuf[3] >> 7) & 0x01));
                uint8_t ch = (tagBuf[3] >> 3) & 0x0F;
                aacProfile = (aot > 0 && aot <= 4) ? (uint8_t)(aot - 1) : 1;
                aacFreqIdx = (sfi < 13) ? sfi : 4;
                aacChanCfg = (ch > 0 && ch <= 7) ? ch : 2;
                hasAACConfig = YES;
                continue;
            }
            if (aacPktType != 1 || !hasAACConfig || !segOpen || !hasBaseTs || dataSize <= 2) continue;

            uint32_t relMs = (tsMs >= baseTsMs) ? (tsMs - baseTsMs) : lastTsMs;
            uint64_t flvPts90 = ((uint64_t)relMs * 90ULL) + 90000ULL;
            uint32_t srate = (aacFreqIdx < 13) ? kTC6AACRates[aacFreqIdx] : 44100;
            if (srate == 0) srate = 44100;

            uint64_t pts90 = flvPts90;
            if (!hasAudioClock) {
                hasAudioClock = YES;
                audioBasePts90 = flvPts90;
                audioSampleCount = 0;
                pts90 = flvPts90;
            } else {
                pts90 = audioBasePts90 + ((audioSampleCount * 90000ULL) / (uint64_t)srate);
                uint64_t diff = (pts90 > flvPts90) ? (pts90 - flvPts90) : (flvPts90 - pts90);
                if (diff > 13500ULL) { // Resync only if real discontinuity > 150ms
                    TC6FlushAudioBatch(audioBatch, &audioBatchFrames, audioBatchPts90, pesScratch, curSeg, &ccAud);
                    audioBasePts90 = flvPts90;
                    audioSampleCount = 0;
                    pts90 = flvPts90;
                }
            }
            audioSampleCount += 1024ULL;

            size_t rawLen = dataSize - 2;
            size_t adtsLen = rawLen + 7;
            if (adtsLen > 8191) continue;

            unsigned char adts[7];
            adts[0] = 0xFF;
            adts[1] = 0xF1; // MPEG-4, Layer 0, no CRC
            adts[2] = (unsigned char)((aacProfile << 6) | ((aacFreqIdx & 0x0F) << 2) | ((aacChanCfg >> 2) & 0x01));
            adts[3] = (unsigned char)(((aacChanCfg & 0x03) << 6) | ((adtsLen >> 11) & 0x03));
            adts[4] = (unsigned char)((adtsLen >> 3) & 0xFF);
            adts[5] = (unsigned char)(((adtsLen & 0x07) << 5) | 0x1F);
            adts[6] = 0xFC;

            if (audioBatchFrames == 0) {
                audioBatchPts90 = pts90;
            }
            [audioBatch appendBytes:adts length:7];
            [audioBatch appendBytes:tagBuf + 2 length:rawLen];
            audioBatchFrames++;
            if (audioBatchFrames >= 6 || audioBatch.length >= 4096) {
                TC6FlushAudioBatch(audioBatch, &audioBatchFrames, audioBatchPts90, pesScratch, curSeg, &ccAud);
            }
        }
    }

    if (segOpen && curSeg.length > 376 && !self.token.cancelled) {
        TC6FlushAudioBatch(audioBatch, &audioBatchFrames, audioBatchPts90, pesScratch, curSeg, &ccAud);
        uint32_t d = (lastTsMs > segStartMs) ? (lastTsMs - segStartMs) : 2000;
        [self pushCompletedSegment:curSeg durationMs:d];
    }

    if (tagBuf) free(tagBuf);
    if (reader.buf) free(reader.buf);
    [self.token detachSocketFD];
    TC6ConnClose(up);
    free(up);

    [self.cond lock];
    self.ended = YES;
    [self.cond broadcast];
    [self.cond unlock];
}

@end

// ============================================================================
// TC6StreamProxy (Instant-Cancel Localhost Range Streamer & Live FLV->HLS Remuxer)
// ============================================================================
static BOOL TC6SendAllClientFD(int fd, const unsigned char *data, size_t len) {
    size_t sent = 0;
    while (sent < len) {
        ssize_t n = send(fd, data + sent, len - sent, 0);
        if (n <= 0) return NO;
        sent += (size_t)n;
    }
    return YES;
}

@interface TC6StreamProxy ()
@property (nonatomic, assign) int listenFD;
@property (nonatomic, assign) uint16_t port;
@property (nonatomic, strong) NSMutableDictionary *urlMap;
@property (nonatomic, strong) NSMutableDictionary *cookieMap;
@property (nonatomic, assign) NSUInteger nextId;
@property (nonatomic, strong) NSObject *lockObj;
@property (nonatomic, strong) NSMutableArray *activeTokens;
@property (nonatomic, strong) TC6LiveRemuxSession *liveSession;
@end

@implementation TC6StreamProxy

+ (TC6StreamProxy *)sharedProxy {
    static TC6StreamProxy *sP = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sP = [[TC6StreamProxy alloc] init];
    });
    return sP;
}

- (id)init {
    self = [super init];
    if (self) {
        self.listenFD = -1;
        self.urlMap = [NSMutableDictionary dictionary];
        self.cookieMap = [NSMutableDictionary dictionary];
        self.lockObj = [[NSObject alloc] init];
        self.activeTokens = [NSMutableArray array];
    }
    return self;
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

    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) { close(fd); return NO; }
    socklen_t alen = sizeof(addr);
    if (getsockname(fd, (struct sockaddr *)&addr, &alen) != 0) { close(fd); return NO; }
    if (listen(fd, 16) != 0) { close(fd); return NO; }

    self.listenFD = fd;
    self.port = ntohs(addr.sin_port);

    __weak TC6StreamProxy *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        while (1) {
            TC6StreamProxy *strongSelf = weakSelf;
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
                [strongSelf handleStreamClient:clientFD];
            });
        }
    });
    return YES;
}

- (void)stopLiveStream {
    TC6LiveRemuxSession *old = nil;
    @synchronized(self.lockObj) {
        old = self.liveSession;
        self.liveSession = nil;
    }
    if (old) [old stop];
}

- (NSURL *)startLiveFLVStreamWithURL:(NSString *)flvURL fallbackHLSURL:(NSString *)hlsURL {
    [self stopLiveStream];
    if (flvURL.length == 0) {
        return hlsURL.length > 0 ? [NSURL URLWithString:hlsURL] : nil;
    }
    if (![self startIfNeeded]) {
        return hlsURL.length > 0 ? [NSURL URLWithString:hlsURL] : nil;
    }
    NSString *key = nil;
    TC6LiveRemuxSession *sess = nil;
    @synchronized(self.lockObj) {
        self.nextId++;
        key = [NSString stringWithFormat:@"l%lu", (unsigned long)self.nextId];
        sess = [[TC6LiveRemuxSession alloc] initWithKey:key flvURL:flvURL];
        self.liveSession = sess;
    }
    [sess startRemuxLoop];
    return [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u/live/%@/index.m3u8", (unsigned int)self.port, key]];
}

- (void)cancelActiveStreams {
    NSArray *toCancel = nil;
    @synchronized(self.lockObj) {
        toCancel = [self.activeTokens copy];
        [self.activeTokens removeAllObjects];
    }
    for (TC6DownloadToken *t in toCancel) {
        [t cancel];
    }
}

- (NSURL *)streamURLForRemoteURL:(NSString *)remoteURL cookieHeader:(NSString *)cookieHeader {
    if (remoteURL.length == 0) return nil;
    if (![self startIfNeeded]) return [NSURL URLWithString:remoteURL];
    NSString *key = nil;
    @synchronized(self.lockObj) {
        self.nextId++;
        key = [NSString stringWithFormat:@"s%lu", (unsigned long)self.nextId];
        [self.urlMap setObject:remoteURL forKey:key];
        if (cookieHeader.length > 0) [self.cookieMap setObject:cookieHeader forKey:key];
        if (self.urlMap.count > 40) {
            NSArray *keys = [self.urlMap allKeys];
            for (NSUInteger i = 0; i < 15 && i < keys.count; i++) {
                NSString *k = [keys objectAtIndex:i];
                if (![k isEqualToString:key]) {
                    [self.urlMap removeObjectForKey:k];
                    [self.cookieMap removeObjectForKey:k];
                }
            }
        }
    }
    return [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u/%@.mp4", (unsigned int)self.port, key]];
}

- (void)handleLiveRequestPath:(NSString *)path method:(NSString *)method clientFD:(int)clientFD {
    // Expected: /live/<key>/index.m3u8 or /live/<key>/seg_<seq>.ts
    NSString *cleanPath = path;
    NSRange qPos = [cleanPath rangeOfString:@"?"];
    if (qPos.location != NSNotFound) cleanPath = [cleanPath substringToIndex:qPos.location];
    NSArray *parts = [cleanPath componentsSeparatedByString:@"/"];
    // parts: @"", @"live", @"<key>", @"<file>"
    TC6LiveRemuxSession *sess = nil;
    @synchronized(self.lockObj) {
        sess = self.liveSession;
    }
    if (!sess || parts.count < 4 || ![[parts objectAtIndex:2] isEqualToString:sess.sessionKey]) {
        const char *nf = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        TC6SendAllClientFD(clientFD, (const unsigned char *)nf, strlen(nf));
        close(clientFD);
        return;
    }
    NSString *fname = [parts objectAtIndex:3];
    if ([fname isEqualToString:@"index.m3u8"]) {
        NSString *m3u8 = [sess buildPlaylistWaitingIfNeeded];
        if (m3u8.length == 0) {
            const char *er = "HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
            TC6SendAllClientFD(clientFD, (const unsigned char *)er, strlen(er));
            close(clientFD);
            return;
        }
        NSData *body = [m3u8 dataUsingEncoding:NSUTF8StringEncoding];
        NSString *hdr = [NSString stringWithFormat:
            @"HTTP/1.1 200 OK\r\nContent-Type: application/vnd.apple.mpegurl\r\nCache-Control: no-cache\r\nContent-Length: %lu\r\nConnection: close\r\n\r\n",
            (unsigned long)body.length];
        NSData *hd = [hdr dataUsingEncoding:NSUTF8StringEncoding];
        TC6SendAllClientFD(clientFD, (const unsigned char *)[hd bytes], [hd length]);
        if (![method isEqualToString:@"HEAD"]) {
            TC6SendAllClientFD(clientFD, (const unsigned char *)[body bytes], [body length]);
        }
        close(clientFD);
        return;
    }
    if ([fname hasPrefix:@"seg_"] && [fname hasSuffix:@".ts"]) {
        NSString *numStr = [[fname substringFromIndex:4] stringByReplacingOccurrencesOfString:@".ts" withString:@""];
        NSUInteger seq = (NSUInteger)[numStr integerValue];
        NSData *segData = [sess segmentDataForSeq:seq];
        if (!segData || segData.length == 0) {
            const char *nf = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
            TC6SendAllClientFD(clientFD, (const unsigned char *)nf, strlen(nf));
            close(clientFD);
            return;
        }
        NSString *hdr = [NSString stringWithFormat:
            @"HTTP/1.1 200 OK\r\nContent-Type: video/MP2T\r\nCache-Control: no-cache\r\nContent-Length: %lu\r\nConnection: close\r\n\r\n",
            (unsigned long)segData.length];
        NSData *hd = [hdr dataUsingEncoding:NSUTF8StringEncoding];
        TC6SendAllClientFD(clientFD, (const unsigned char *)[hd bytes], [hd length]);
        if (![method isEqualToString:@"HEAD"]) {
            TC6SendAllClientFD(clientFD, (const unsigned char *)[segData bytes], [segData length]);
        }
        close(clientFD);
        return;
    }
    const char *nf = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
    TC6SendAllClientFD(clientFD, (const unsigned char *)nf, strlen(nf));
    close(clientFD);
}

- (void)handleStreamClient:(int)clientFD {
    struct timeval tv;
    tv.tv_sec = 15;
    tv.tv_usec = 0;
    setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

    char *reqBuf = (char *)malloc(4096);
    if (!reqBuf) { close(clientFD); return; }
    ssize_t n = recv(clientFD, reqBuf, 4095, 0);
    if (n <= 0) { free(reqBuf); close(clientFD); return; }
    reqBuf[n] = '\0';

    NSString *reqStr = [[NSString alloc] initWithBytes:reqBuf length:(NSUInteger)n encoding:NSISOLatin1StringEncoding];
    free(reqBuf);
    NSArray *lines = [reqStr componentsSeparatedByString:@"\r\n"];
    if (lines.count == 0) { close(clientFD); return; }
    NSArray *firstParts = [[lines objectAtIndex:0] componentsSeparatedByString:@" "];
    if (firstParts.count < 2) { close(clientFD); return; }

    NSString *method = [firstParts objectAtIndex:0];
    NSString *path = [firstParts objectAtIndex:1];
    if ([path hasPrefix:@"/live/"]) {
        [self handleLiveRequestPath:path method:method clientFD:clientFD];
        return;
    }
    NSString *rangeHeader = nil;
    for (NSUInteger i = 1; i < lines.count; i++) {
        NSString *line = [lines objectAtIndex:i];
        if ([[line lowercaseString] hasPrefix:@"range:"]) {
            rangeHeader = [[line substringFromIndex:6] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            break;
        }
    }

    NSString *key = [[path stringByReplacingOccurrencesOfString:@"/" withString:@""] stringByReplacingOccurrencesOfString:@".mp4" withString:@""];
    NSString *remoteURL = nil;
    NSString *cookieHeader = nil;
    @synchronized(self.lockObj) {
        remoteURL = [self.urlMap objectForKey:key];
        cookieHeader = [self.cookieMap objectForKey:key];
    }
    if (remoteURL.length == 0) {
        const char *nf = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        TC6SendAllClientFD(clientFD, (const unsigned char *)nf, strlen(nf));
        close(clientFD);
        return;
    }

    TC6DownloadToken *tok = [[TC6DownloadToken alloc] init];
    @synchronized(self.lockObj) {
        [self.activeTokens addObject:tok];
    }

    NSString *curURL = remoteURL;
    TC6Conn *up = (TC6Conn *)calloc(1, sizeof(TC6Conn));
    BOOL connected = NO;
    NSMutableData *upHdrBuf = nil;
    NSUInteger sepPos = NSNotFound;
    NSInteger statusCode = 0;
    NSMutableDictionary *upHeaders = nil;

    unsigned char *tmp = (unsigned char *)malloc(4096);
    for (int hop = 0; hop < 5 && up && tmp && !tok.cancelled; hop++) {
        NSURL *u = [NSURL URLWithString:curURL];
        if (!u || !u.host) break;
        BOOL useTLS = [[u.scheme lowercaseString] isEqualToString:@"https"];
        NSInteger port = u.port ? [u.port integerValue] : (useTLS ? 443 : 80);
        NSString *upPath = TC6URLPathAndQuery(u);

        if (!TC6ConnOpen(up, u.host, port, useTLS, 12, NULL)) break;
        [tok attachSocketFD:up->fd];
        if (tok.cancelled) { [tok detachSocketFD]; TC6ConnClose(up); break; }

        NSMutableString *outReq = [NSMutableString stringWithFormat:
            @"%@ %@ HTTP/1.1\r\nHost: %@\r\nUser-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36\r\nReferer: https://www.tiktok.com/\r\nAccept: */*\r\nConnection: close\r\n",
            method, upPath, u.host];
        if (rangeHeader.length > 0) [outReq appendFormat:@"Range: %@\r\n", rangeHeader];
        if (cookieHeader.length > 0 && TC6HostAllowsTikTokCookies(u.host)) {
            [outReq appendFormat:@"Cookie: %@\r\n", cookieHeader];
        }
        [outReq appendString:@"\r\n"];

        NSData *rd = [outReq dataUsingEncoding:NSUTF8StringEncoding];
        if (!TC6ConnWriteAll(up, (const unsigned char *)[rd bytes], [rd length])) {
            [tok detachSocketFD];
            TC6ConnClose(up);
            break;
        }

        upHdrBuf = [NSMutableData dataWithCapacity:8192];
        sepPos = NSNotFound;
        while (upHdrBuf.length < 32768 && !tok.cancelled) {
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
        if (sepPos == NSNotFound || tok.cancelled) {
            [tok detachSocketFD];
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
            [tok detachSocketFD];
            TC6ConnClose(up);
            curURL = [[NSURL URLWithString:loc relativeToURL:u] absoluteString];
            continue;
        }
        connected = YES;
        break;
    }
    if (tmp) free(tmp);

    if (connected && sepPos != NSNotFound && !tok.cancelled) {
        NSString *statusText = (statusCode == 206) ? @"Partial Content" : @"OK";
        NSMutableString *clientResp = [NSMutableString stringWithFormat:@"HTTP/1.1 %ld %@\r\n", (long)statusCode, statusText];
        NSString *ct = [upHeaders objectForKey:@"content-type"];
        [clientResp appendFormat:@"Content-Type: %@\r\n", ct.length > 0 ? ct : @"video/mp4"];
        if ([upHeaders objectForKey:@"content-length"]) [clientResp appendFormat:@"Content-Length: %@\r\n", [upHeaders objectForKey:@"content-length"]];
        if ([upHeaders objectForKey:@"content-range"]) [clientResp appendFormat:@"Content-Range: %@\r\n", [upHeaders objectForKey:@"content-range"]];
        [clientResp appendString:@"Accept-Ranges: bytes\r\nConnection: close\r\n\r\n"];

        NSData *respHdrData = [clientResp dataUsingEncoding:NSUTF8StringEncoding];
        BOOL ok = TC6SendAllClientFD(clientFD, (const unsigned char *)[respHdrData bytes], [respHdrData length]);
        NSUInteger bodyStart = sepPos + 4;
        if (ok && ![method isEqualToString:@"HEAD"] && bodyStart < upHdrBuf.length) {
            const unsigned char *b = (const unsigned char *)[upHdrBuf bytes];
            ok = TC6SendAllClientFD(clientFD, b + bodyStart, upHdrBuf.length - bodyStart);
        }
        if (ok && ![method isEqualToString:@"HEAD"]) {
            unsigned char *streamBuf = (unsigned char *)malloc(16384);
            if (streamBuf) {
                while (!tok.cancelled) {
                    int r = TC6ConnReadSome(up, streamBuf, 16384);
                    if (r <= 0) break;
                    if (!TC6SendAllClientFD(clientFD, streamBuf, (size_t)r)) break;
                }
                free(streamBuf);
            }
        }
    } else if (!tok.cancelled) {
        const char *err = "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        TC6SendAllClientFD(clientFD, (const unsigned char *)err, strlen(err));
    }

    [tok detachSocketFD];
    if (up) {
        if (connected) TC6ConnClose(up);
        free(up);
    }
    @synchronized(self.lockObj) {
        [self.activeTokens removeObject:tok];
    }
    close(clientFD);
}

@end

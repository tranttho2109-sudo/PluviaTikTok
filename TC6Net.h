#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface TC6HTTPResponse : NSObject
@property (nonatomic, assign) NSInteger statusCode;
@property (nonatomic, strong) NSDictionary *headers;
@property (nonatomic, strong) NSArray *setCookies;
@property (nonatomic, strong) NSData *body;
@property (nonatomic, copy) NSString *finalURL;
@property (nonatomic, copy) NSString *errorMessage;
@end

// Synchronous mbedTLS HTTP/HTTPS request (call off main thread!)
TC6HTTPResponse *TC6NetRequestSync(NSString *urlString,
                                   NSString *method,
                                   NSDictionary *extraHeaders,
                                   NSData *requestBody,
                                   NSInteger maxRedirects);

// Async wrapper delivering result on main queue
void TC6NetRequestAsync(NSString *urlString,
                        NSString *method,
                        NSDictionary *extraHeaders,
                        NSData *requestBody,
                        void (^completion)(TC6HTTPResponse *response));

// Native WebP (libwebp) + JPEG/PNG -> UIImage decoder
UIImage *TC6DecodeImageData(NSData *data);

// Base64 decoder (iOS 6 compatible — initWithBase64EncodedString is iOS 7+!)
NSData *TC6Base64Decode(NSString *b64);

// Percent encoder (iOS 6 compatible)
NSString *TC6PercentEncode(NSString *str);

// Keychain sessionid storage
NSString *TC6KeychainGetSessionID(void);
void TC6KeychainSetSessionID(NSString *sessionId);

// Async Image Cache (downloads over mbedTLS + decodes WebP/JPEG/PNG off main thread)
@interface TC6ImageCache : NSObject
+ (TC6ImageCache *)sharedCache;
- (UIImage *)cachedImageForURL:(NSString *)urlString;
- (void)loadImageForURL:(NSString *)urlString completion:(void (^)(UIImage *image))completion;
- (void)clearCache;
@end

// In-App 127.0.0.1 HTTP Range Proxy (bridges AVPlayer -> mbedTLS TikTok CDN!)
@interface TC6VideoProxy : NSObject
+ (TC6VideoProxy *)sharedProxy;
- (BOOL)startIfNeeded;
- (uint16_t)listeningPort;
- (NSURL *)proxyURLForRemoteURL:(NSString *)remoteURL;
@end

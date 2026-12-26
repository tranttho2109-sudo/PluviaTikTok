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

// Cancellable download token (immediately interrupts socket recv on swipe!)
@interface TC6DownloadToken : NSObject
@property (atomic, assign) BOOL cancelled;
- (void)cancel;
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

// Detect 1-frame static-image MP4s (e.g. stsz sample_count == 1) so cover stays visible!
BOOL TC6MP4FileIsSingleStaticFrame(NSString *filePath);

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

// Single-Connection Local MP4/MP3 Cache & Prefetcher (for short videos <= 10 MB & audio)
@interface TC6VideoCache : NSObject
+ (TC6VideoCache *)sharedCache;
- (void)prepareCacheDirectory;
- (NSURL *)cachedFileURLForKey:(NSString *)cacheKey isAudio:(BOOL)isAudio;
- (void)removeCachedFileForKey:(NSString *)cacheKey isAudio:(BOOL)isAudio;
- (TC6DownloadToken *)fetchMediaKey:(NSString *)cacheKey
                                url:(NSString *)remoteURL
                       cookieHeader:(NSString *)cookieHeader
                            isAudio:(BOOL)isAudio
                           progress:(void (^)(float fraction))progress
                         completion:(void (^)(NSURL *localFileURL, NSString *errorMsg))completion;
- (void)prefetchVideoKey:(NSString *)cacheKey url:(NSString *)remoteURL cookieHeader:(NSString *)cookieHeader;
- (void)cancelActiveAndPrefetch;
- (void)pruneCacheKeepingKeys:(NSSet *)keepKeys;
- (BOOL)downloadSyncForTestURL:(NSString *)remoteURL
                      bytesOut:(NSUInteger *)bytesOut
                         msOut:(NSInteger *)msOut
                        errOut:(NSString **)errOut;
@end

// Instant-Cancel Localhost Range Streamer & Live FLV->HLS Remuxer
@interface TC6StreamProxy : NSObject
+ (TC6StreamProxy *)sharedProxy;
- (BOOL)startIfNeeded;
- (NSURL *)streamURLForRemoteURL:(NSString *)remoteURL cookieHeader:(NSString *)cookieHeader;
- (NSURL *)startLiveFLVStreamWithURL:(NSString *)flvURL fallbackHLSURL:(NSString *)hlsURL;
- (void)stopLiveStream;
- (void)cancelActiveStreams;
@end

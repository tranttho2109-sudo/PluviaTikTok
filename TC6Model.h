#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

extern NSString * const TC6AccountDidChangeNotification;
extern NSString * const TC6FavoritesDidChangeNotification;

@interface TC6Video : NSObject
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *authorId;
@property (nonatomic, copy) NSString *authorUniqueId;
@property (nonatomic, copy) NSString *authorNickname;
@property (nonatomic, copy) NSString *authorAvatarURL;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, copy) NSString *playURL;
@property (nonatomic, copy) NSString *fallbackPlayURL;
@property (nonatomic, copy) NSString *musicURL;
@property (nonatomic, copy) NSString *mediaCookie;
@property (nonatomic, strong) NSArray *imageURLs;
@property (nonatomic, assign) NSUInteger fileSize;
@property (nonatomic, copy) NSString *musicTitle;
@property (nonatomic, copy) NSString *musicAuthor;
@property (nonatomic, assign) double likeCount;
@property (nonatomic, assign) double commentCount;
@property (nonatomic, assign) double shareCount;
@property (nonatomic, assign) double playCount;
@property (nonatomic, assign) NSInteger duration;
@property (nonatomic, assign) BOOL authorIsLive;
- (BOOL)isPhotoSlideshow;
- (NSDictionary *)toDictionary;
+ (TC6Video *)fromDictionary:(NSDictionary *)dict;
@end

@interface TC6UserResult : NSObject
@property (nonatomic, copy) NSString *uniqueId;
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, copy) NSString *avatarURL;
@property (nonatomic, copy) NSString *signature;
@property (nonatomic, copy) NSString *roomId;
@property (nonatomic, assign) double followingCount;
@property (nonatomic, assign) double followerCount;
@property (nonatomic, assign) double heartCount;
@property (nonatomic, assign) NSInteger videoCount;
@property (nonatomic, assign) BOOL verified;
- (BOOL)isLive;
@end

@interface TC6Comment : NSObject
@property (nonatomic, copy) NSString *commentId;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *authorName;
@property (nonatomic, copy) NSString *authorAvatarURL;
@property (nonatomic, assign) double likeCount;
@property (nonatomic, assign) NSInteger replyCount;
@property (nonatomic, assign) double createTime;
@property (nonatomic, assign) BOOL isReply;
@property (nonatomic, assign) BOOL repliesExpanded;
@property (nonatomic, assign) BOOL loadingReplies;
@end

@interface TC6LiveRoom : NSObject
@property (nonatomic, copy) NSString *uniqueId;
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, copy) NSString *avatarURL;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *coverURL;
@property (nonatomic, copy) NSString *flvURL;
@property (nonatomic, copy) NSString *hlsURL;
@property (nonatomic, copy) NSString *qualityLabel;
@property (nonatomic, assign) double viewerCount;
@property (nonatomic, assign) BOOL isLive;
@end

@interface TC6Config : NSObject
+ (TC6Config *)sharedConfig;
@property (nonatomic, copy) NSString *regionCode;
@property (nonatomic, copy) NSString *regionDisplayName;
@property (nonatomic, copy) NSString *languageLabel;
@property (nonatomic, copy) NSString *signedInUsername;
@property (nonatomic, assign) NSInteger feedSourceMode; // 0=Auto(Direct if signed in), 1=Direct TikTok SSR, 2=TikWM
@property (nonatomic, assign) BOOL videoFillMode; // NO=Fit 100% (default), YES=Fill
@property (nonatomic, assign) BOOL muted;
- (NSString *)feedSourceDisplayName;
- (NSString *)videoFitDisplayName;
- (NSString *)sessionId;
- (BOOL)isSignedIn;
- (void)saveSessionId:(NSString *)sessionId username:(NSString *)username;
- (void)signOut;
- (NSArray *)availableRegionCodes;
- (NSArray *)availableRegionNames;
- (void)save;
@end

@interface TC6Store : NSObject
+ (TC6Store *)sharedStore;
- (NSArray *)favoriteVideos;
- (BOOL)isVideoFavorited:(NSString *)videoId;
- (BOOL)toggleFavoriteVideo:(TC6Video *)video;
- (NSArray *)recentSearches;
- (void)addRecentSearch:(NSString *)query;
- (void)removeRecentSearchAtIndex:(NSUInteger)idx;
- (void)clearRecentSearches;
@end

@interface TC6TikTokAPI : NSObject
+ (TC6TikTokAPI *)sharedAPI;
- (void)fetchFeedForTab:(NSInteger)tabIndex
                 region:(NSString *)region
             isLoadMore:(BOOL)isLoadMore
             completion:(void (^)(NSArray *videos, NSString *errorMsg))completion;
- (void)fetchSearchSuggestionsForKeyword:(NSString *)keyword
                              completion:(void (^)(NSArray *suggestions))completion;
- (void)searchUsersWithKeyword:(NSString *)keyword
                    completion:(void (^)(NSArray *users, NSString *errorMsg))completion;
- (void)searchVideosWithKeyword:(NSString *)keyword
                     completion:(void (^)(NSArray *videos, NSString *errorMsg))completion;
- (void)fetchUserProfile:(NSString *)uniqueId
              completion:(void (^)(TC6UserResult *user, NSArray *videos, NSString *errorMsg))completion;
- (void)fetchLiveRoomForUser:(NSString *)uniqueId
                  completion:(void (^)(TC6LiveRoom *room, NSString *errorMsg))completion;
- (void)checkCreatorLiveStatus:(NSString *)uniqueId
                    completion:(void (^)(BOOL isLive))completion;
- (void)resolveVideoById:(NSString *)videoId
          authorUniqueId:(NSString *)authorUniqueId
              completion:(void (^)(TC6Video *video, NSString *errorMsg))completion;
- (void)fetchCommentsForVideoId:(NSString *)videoId
                         cursor:(NSInteger)cursor
                     completion:(void (^)(NSArray *comments, NSInteger nextCursor, BOOL hasMore, NSString *errorMsg))completion;
- (void)fetchRepliesForVideoId:(NSString *)videoId
                     commentId:(NSString *)commentId
                    completion:(void (^)(NSArray *replies, NSString *errorMsg))completion;
- (void)requestQRCodeWithCompletion:(void (^)(UIImage *qrImage, NSString *token, NSString *errorMsg))completion;
- (void)pollQRToken:(NSString *)token
         completion:(void (^)(NSString *status, NSString *sessionId, NSString *errorMsg))completion;
- (void)runPipelineTestWithCompletion:(void (^)(NSString *report))completion;
@end

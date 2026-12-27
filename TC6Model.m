#import "TC6Model.h"
#import "TC6Net.h"

NSString * const TC6AccountDidChangeNotification = @"TC6AccountDidChangeNotification";
NSString * const TC6FavoritesDidChangeNotification = @"TC6FavoritesDidChangeNotification";

static double TC6SafeDouble(id obj) {
    if ([obj isKindOfClass:[NSNumber class]] || [obj isKindOfClass:[NSString class]]) {
        return [obj doubleValue];
    }
    return 0.0;
}

static NSInteger TC6SafeInt(id obj) {
    if ([obj isKindOfClass:[NSNumber class]] || [obj isKindOfClass:[NSString class]]) {
        return [obj integerValue];
    }
    return 0;
}

static NSString *TC6NormalizeTikWMURL(NSString *u) {
    if (!u || u.length == 0) return @"";
    if ([u hasPrefix:@"//"]) return [@"https:" stringByAppendingString:u];
    if ([u hasPrefix:@"/"]) return [@"https://www.tikwm.com" stringByAppendingString:u];
    return u;
}

// ============================================================================
// TC6Video
// ============================================================================
@implementation TC6Video

- (BOOL)isPhotoSlideshow {
    return (self.imageURLs.count > 0 || (self.duration == 0 && self.fileSize == 0));
}

- (NSDictionary *)toDictionary {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    if (self.videoId) [d setObject:self.videoId forKey:@"videoId"];
    if (self.title) [d setObject:self.title forKey:@"title"];
    if (self.authorId) [d setObject:self.authorId forKey:@"authorId"];
    if (self.authorUniqueId) [d setObject:self.authorUniqueId forKey:@"authorUniqueId"];
    if (self.authorNickname) [d setObject:self.authorNickname forKey:@"authorNickname"];
    if (self.authorAvatarURL) [d setObject:self.authorAvatarURL forKey:@"authorAvatarURL"];
    if (self.coverURL) [d setObject:self.coverURL forKey:@"coverURL"];
    if (self.playURL) [d setObject:self.playURL forKey:@"playURL"];
    if (self.fallbackPlayURL) [d setObject:self.fallbackPlayURL forKey:@"fallbackPlayURL"];
    if (self.musicURL) [d setObject:self.musicURL forKey:@"musicURL"];
    if (self.imageURLs.count > 0) [d setObject:self.imageURLs forKey:@"imageURLs"];
    [d setObject:[NSNumber numberWithUnsignedInteger:self.fileSize] forKey:@"fileSize"];
    if (self.musicTitle) [d setObject:self.musicTitle forKey:@"musicTitle"];
    if (self.musicAuthor) [d setObject:self.musicAuthor forKey:@"musicAuthor"];
    [d setObject:[NSNumber numberWithDouble:self.likeCount] forKey:@"likeCount"];
    [d setObject:[NSNumber numberWithDouble:self.commentCount] forKey:@"commentCount"];
    [d setObject:[NSNumber numberWithDouble:self.shareCount] forKey:@"shareCount"];
    [d setObject:[NSNumber numberWithDouble:self.playCount] forKey:@"playCount"];
    [d setObject:[NSNumber numberWithInteger:self.duration] forKey:@"duration"];
    return d;
}

+ (TC6Video *)fromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    NSString *vid = [dict objectForKey:@"videoId"];
    if (![vid isKindOfClass:[NSString class]] || vid.length == 0) return nil;
    TC6Video *v = [[TC6Video alloc] init];
    v.videoId = vid;
    v.title = [dict objectForKey:@"title"] ? [dict objectForKey:@"title"] : @"";
    v.authorId = [dict objectForKey:@"authorId"] ? [dict objectForKey:@"authorId"] : @"";
    v.authorUniqueId = [dict objectForKey:@"authorUniqueId"] ? [dict objectForKey:@"authorUniqueId"] : @"tiktok";
    v.authorNickname = [dict objectForKey:@"authorNickname"] ? [dict objectForKey:@"authorNickname"] : @"TikTok";
    v.authorAvatarURL = [dict objectForKey:@"authorAvatarURL"] ? [dict objectForKey:@"authorAvatarURL"] : @"";
    v.coverURL = [dict objectForKey:@"coverURL"] ? [dict objectForKey:@"coverURL"] : @"";
    v.playURL = [dict objectForKey:@"playURL"] ? [dict objectForKey:@"playURL"] : @"";
    v.fallbackPlayURL = [dict objectForKey:@"fallbackPlayURL"] ? [dict objectForKey:@"fallbackPlayURL"] : @"";
    v.musicURL = [dict objectForKey:@"musicURL"] ? [dict objectForKey:@"musicURL"] : @"";
    id imgs = [dict objectForKey:@"imageURLs"];
    v.imageURLs = [imgs isKindOfClass:[NSArray class]] ? (NSArray *)imgs : [NSArray array];
    NSInteger fs = TC6SafeInt([dict objectForKey:@"fileSize"]);
    v.fileSize = (fs > 0) ? (NSUInteger)fs : 0;
    v.musicTitle = [dict objectForKey:@"musicTitle"] ? [dict objectForKey:@"musicTitle"] : @"original sound";
    v.musicAuthor = [dict objectForKey:@"musicAuthor"] ? [dict objectForKey:@"musicAuthor"] : @"";
    v.likeCount = TC6SafeDouble([dict objectForKey:@"likeCount"]);
    v.commentCount = TC6SafeDouble([dict objectForKey:@"commentCount"]);
    v.shareCount = TC6SafeDouble([dict objectForKey:@"shareCount"]);
    v.playCount = TC6SafeDouble([dict objectForKey:@"playCount"]);
    v.duration = TC6SafeInt([dict objectForKey:@"duration"]);
    return v;
}

@end

@implementation TC6UserResult
- (BOOL)isLive {
    return (self.roomId.length > 0 && ![self.roomId isEqualToString:@"0"]);
}
@end

@implementation TC6Comment
@end

@implementation TC6LiveRoom
@end

// ============================================================================
// TC6Config
// ============================================================================
@implementation TC6Config

+ (TC6Config *)sharedConfig {
    static TC6Config *sCfg = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sCfg = [[TC6Config alloc] init];
    });
    return sCfg;
}

- (id)init {
    self = [super init];
    if (self) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        NSString *rc = [ud stringForKey:@"TC6RegionCode"];
        self.regionCode = rc.length > 0 ? rc : @"VN";
        NSString *rn = [ud stringForKey:@"TC6RegionName"];
        self.regionDisplayName = rn.length > 0 ? rn : @"Vietnam (VN)";
        NSString *lang = [ud stringForKey:@"TC6Language"];
        self.languageLabel = lang.length > 0 ? lang : @"Auto (English / Vi\u1ec7t)";
        NSString *un = [ud stringForKey:@"TC6SignedInUser"];
        self.signedInUsername = un ? un : @"";
        self.feedSourceMode = [ud integerForKey:@"TC6FeedSourceMode"];
        self.videoFillMode = [ud boolForKey:@"TC6VideoFillMode"];
        self.muted = [ud boolForKey:@"TC6Muted"];
    }
    return self;
}

- (NSString *)feedSourceDisplayName {
    if (self.feedSourceMode == 1) return @"Direct TikTok (SSR)";
    if (self.feedSourceMode == 2) return @"TikWM (Region)";
    return [self isSignedIn] ? @"Auto (Direct TikTok)" : @"Auto (TikWM / Direct)";
}

- (NSString *)videoFitDisplayName {
    return self.videoFillMode ? @"Fill (Tr\u00e0n vi\u1ec1n)" : @"Fit (100% khung)";
}

- (NSString *)sessionId {
    return TC6KeychainGetSessionID();
}

- (BOOL)isSignedIn {
    return ([self sessionId].length > 8);
}

- (void)saveSessionId:(NSString *)sessionId username:(NSString *)username {
    TC6KeychainSetSessionID(sessionId);
    self.signedInUsername = username.length > 0 ? username : @"Signed in";
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:TC6AccountDidChangeNotification object:nil];
}

- (void)signOut {
    TC6KeychainSetSessionID(@"");
    self.signedInUsername = @"";
    [self save];
    [[NSNotificationCenter defaultCenter] postNotificationName:TC6AccountDidChangeNotification object:nil];
}

- (NSArray *)availableRegionCodes {
    return [NSArray arrayWithObjects:@"VN", @"JP", @"US", @"KR", @"GB", @"TH", @"ID", @"FR", nil];
}

- (NSArray *)availableRegionNames {
    return [NSArray arrayWithObjects:
        @"Vietnam (VN)",
        @"Japan (JP)",
        @"United States (US)",
        @"South Korea (KR)",
        @"United Kingdom (GB)",
        @"Thailand (TH)",
        @"Indonesia (ID)",
        @"France (FR)",
        nil];
}

- (void)save {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:(self.regionCode ? self.regionCode : @"VN") forKey:@"TC6RegionCode"];
    [ud setObject:(self.regionDisplayName ? self.regionDisplayName : @"Vietnam (VN)") forKey:@"TC6RegionName"];
    [ud setObject:(self.languageLabel ? self.languageLabel : @"Auto") forKey:@"TC6Language"];
    [ud setObject:(self.signedInUsername ? self.signedInUsername : @"") forKey:@"TC6SignedInUser"];
    [ud setInteger:self.feedSourceMode forKey:@"TC6FeedSourceMode"];
    [ud setBool:self.videoFillMode forKey:@"TC6VideoFillMode"];
    [ud setBool:self.muted forKey:@"TC6Muted"];
    [ud synchronize];
}

@end

// ============================================================================
// TC6Store (Favorites & Recent Searches)
// ============================================================================
@interface TC6Store ()
@property (nonatomic, strong) NSMutableArray *favs;
@property (nonatomic, strong) NSMutableArray *searches;
@end

@implementation TC6Store

+ (TC6Store *)sharedStore {
    static TC6Store *sStore = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sStore = [[TC6Store alloc] init];
    });
    return sStore;
}

- (id)init {
    self = [super init];
    if (self) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        self.favs = [NSMutableArray array];
        self.searches = [NSMutableArray array];

        NSArray *rawF = [ud objectForKey:@"TC6Favorites_v1"];
        if ([rawF isKindOfClass:[NSArray class]]) {
            for (NSDictionary *d in rawF) {
                TC6Video *v = [TC6Video fromDictionary:d];
                if (v) [self.favs addObject:v];
            }
        }
        NSArray *rawS = [ud objectForKey:@"TC6Searches_v1"];
        if ([rawS isKindOfClass:[NSArray class]]) {
            for (id s in rawS) {
                if ([s isKindOfClass:[NSString class]] && ((NSString *)s).length > 0) {
                    [self.searches addObject:s];
                }
            }
        }
    }
    return self;
}

- (void)persist {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSMutableArray *fa = [NSMutableArray arrayWithCapacity:self.favs.count];
    for (TC6Video *v in self.favs) [fa addObject:[v toDictionary]];
    [ud setObject:fa forKey:@"TC6Favorites_v1"];
    [ud setObject:self.searches forKey:@"TC6Searches_v1"];
    [ud synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:TC6FavoritesDidChangeNotification object:nil];
}

- (NSArray *)favoriteVideos { return [self.favs copy]; }
- (NSArray *)recentSearches { return [self.searches copy]; }

- (BOOL)isVideoFavorited:(NSString *)videoId {
    if (videoId.length == 0) return NO;
    for (TC6Video *v in self.favs) {
        if ([v.videoId isEqualToString:videoId]) return YES;
    }
    return NO;
}

- (BOOL)toggleFavoriteVideo:(TC6Video *)video {
    if (!video || video.videoId.length == 0) return NO;
    for (NSUInteger i = 0; i < self.favs.count; i++) {
        TC6Video *v = [self.favs objectAtIndex:i];
        if ([v.videoId isEqualToString:video.videoId]) {
            [self.favs removeObjectAtIndex:i];
            [self persist];
            return NO;
        }
    }
    [self.favs insertObject:video atIndex:0];
    while (self.favs.count > 80) [self.favs removeLastObject];
    [self persist];
    return YES;
}

- (void)addRecentSearch:(NSString *)query {
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    for (NSInteger i = (NSInteger)self.searches.count - 1; i >= 0; i--) {
        if ([[self.searches objectAtIndex:(NSUInteger)i] caseInsensitiveCompare:trimmed] == NSOrderedSame) {
            [self.searches removeObjectAtIndex:(NSUInteger)i];
        }
    }
    [self.searches insertObject:trimmed atIndex:0];
    while (self.searches.count > 16) [self.searches removeLastObject];
    [self persist];
}

- (void)removeRecentSearchAtIndex:(NSUInteger)idx {
    if (idx < self.searches.count) {
        [self.searches removeObjectAtIndex:idx];
        [self persist];
    }
}

- (void)clearRecentSearches {
    [self.searches removeAllObjects];
    [self persist];
}

@end

// ============================================================================
// TC6TikTokAPI (Direct mbedTLS TikTok QR + Profile + Feed + Pipeline Test)
// ============================================================================
static NSString *TC6SafeStr(id obj, NSString *fallback) {
    if ([obj isKindOfClass:[NSString class]]) return (NSString *)obj;
    if ([obj isKindOfClass:[NSNumber class]]) return [(NSNumber *)obj stringValue];
    return fallback;
}

static NSString *TC6ExtractCookieValue(NSArray *setCookies, NSString *cookieName) {
    NSString *prefix = [cookieName stringByAppendingString:@"="];
    for (NSString *sc in setCookies) {
        NSArray *parts = [sc componentsSeparatedByString:@";"];
        for (NSString *p in parts) {
            NSString *t = [p stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if ([t hasPrefix:prefix]) {
                NSString *val = [t substringFromIndex:prefix.length];
                if (val.length > 0) return val;
            }
        }
    }
    return nil;
}

static NSArray *TC6ParseTikWMVideos(NSArray *arr) {
    NSMutableArray *out = [NSMutableArray array];
    if (![arr isKindOfClass:[NSArray class]]) return out;
    for (id item in arr) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *d = (NSDictionary *)item;
        NSString *play = TC6NormalizeTikWMURL(TC6SafeStr([d objectForKey:@"play"], @""));
        NSString *wmplay = TC6NormalizeTikWMURL(TC6SafeStr([d objectForKey:@"wmplay"], @""));
        NSString *musicURL = TC6NormalizeTikWMURL(TC6SafeStr([d objectForKey:@"music"], @""));
        if (play.length == 0) play = wmplay;

        NSMutableArray *parsedImgs = [NSMutableArray array];
        id rawImgs = [d objectForKey:@"images"];
        if ([rawImgs isKindOfClass:[NSArray class]]) {
            for (id imgItem in (NSArray *)rawImgs) {
                NSString *iu = TC6NormalizeTikWMURL(TC6SafeStr(imgItem, @""));
                if (iu.length > 0) [parsedImgs addObject:iu];
            }
        }
        if (play.length == 0 && parsedImgs.count == 0) continue;

        TC6Video *v = [[TC6Video alloc] init];
        v.videoId = TC6SafeStr([d objectForKey:@"video_id"], TC6SafeStr([d objectForKey:@"id"], @""));
        v.title = TC6SafeStr([d objectForKey:@"title"], @"");
        v.playURL = play;
        v.fallbackPlayURL = (wmplay.length > 0 && ![wmplay isEqualToString:play]) ? wmplay : @"";
        v.musicURL = (musicURL.length > 0) ? musicURL : play;
        v.imageURLs = parsedImgs;
        NSInteger fSize = TC6SafeInt([d objectForKey:@"size"]);
        v.fileSize = (fSize > 0) ? (NSUInteger)fSize : 0;
        v.coverURL = TC6NormalizeTikWMURL(TC6SafeStr([d objectForKey:@"cover"], TC6SafeStr([d objectForKey:@"origin_cover"], @"")));
        if (v.coverURL.length == 0 && parsedImgs.count > 0) {
            v.coverURL = [parsedImgs objectAtIndex:0];
        }
        v.duration = TC6SafeInt([d objectForKey:@"duration"]);
        v.likeCount = TC6SafeDouble([d objectForKey:@"digg_count"]);
        v.commentCount = TC6SafeDouble([d objectForKey:@"comment_count"]);
        v.shareCount = TC6SafeDouble([d objectForKey:@"share_count"]);
        v.playCount = TC6SafeDouble([d objectForKey:@"play_count"]);

        NSDictionary *au = [d objectForKey:@"author"];
        if ([au isKindOfClass:[NSDictionary class]]) {
            v.authorId = TC6SafeStr([au objectForKey:@"id"], @"");
            v.authorUniqueId = TC6SafeStr([au objectForKey:@"unique_id"], @"tiktok");
            v.authorNickname = TC6SafeStr([au objectForKey:@"nickname"], v.authorUniqueId);
            v.authorAvatarURL = TC6NormalizeTikWMURL(TC6SafeStr([au objectForKey:@"avatar"], @""));
        } else {
            v.authorUniqueId = @"tiktok";
            v.authorNickname = @"TikTok";
            v.authorAvatarURL = @"";
        }

        NSDictionary *mi = [d objectForKey:@"music_info"];
        if ([mi isKindOfClass:[NSDictionary class]]) {
            v.musicTitle = TC6SafeStr([mi objectForKey:@"title"], @"original sound");
            v.musicAuthor = TC6SafeStr([mi objectForKey:@"author"], v.authorNickname);
        } else {
            v.musicTitle = @"original sound";
            v.musicAuthor = v.authorNickname;
        }
        [out addObject:v];
    }
    return out;
}

static NSString *TC6JoinCookies(NSArray *setCookies, NSString *extraSessionId) {
    NSMutableArray *pairs = [NSMutableArray array];
    if (extraSessionId.length > 8) {
        [pairs addObject:[NSString stringWithFormat:@"sessionid=%@", extraSessionId]];
    }
    for (NSString *sc in setCookies) {
        NSRange semi = [sc rangeOfString:@";"];
        NSString *kv = (semi.location != NSNotFound) ? [sc substringToIndex:semi.location] : sc;
        kv = [kv stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (kv.length > 2 && [kv rangeOfString:@"="].location != NSNotFound) {
            [pairs addObject:kv];
        }
    }
    return [pairs componentsJoinedByString:@"; "];
}

static NSArray *TC6ParseTikTokSSRItems(NSArray *items, NSString *mediaCookie) {
    NSMutableArray *out = [NSMutableArray array];
    if (![items isKindOfClass:[NSArray class]]) return out;
    for (id obj in items) {
        if (![obj isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *it = (NSDictionary *)obj;
        NSDictionary *vd = [it objectForKey:@"video"];
        NSDictionary *au = [it objectForKey:@"author"];
        NSDictionary *st = [it objectForKey:@"stats"];
        NSDictionary *mu = [it objectForKey:@"music"];
        NSDictionary *ip = [it objectForKey:@"imagePost"];

        NSString *vid = TC6SafeStr([it objectForKey:@"id"], @"");
        if (vid.length == 0) continue;

        // Pick best H.264 stream from bitrateInfo for iPhone 4S hardware decoder!
        NSString *bestH264 = @"";
        NSUInteger bestH264Size = 0;
        NSString *anyPlay = [vd isKindOfClass:[NSDictionary class]] ? TC6SafeStr([vd objectForKey:@"playAddr"], @"") : @"";
        NSString *fallbackURL = [vd isKindOfClass:[NSDictionary class]] ? TC6SafeStr([vd objectForKey:@"downloadAddr"], @"") : @"";

        NSArray *bitrates = [vd isKindOfClass:[NSDictionary class]] ? [vd objectForKey:@"bitrateInfo"] : nil;
        if ([bitrates isKindOfClass:[NSArray class]]) {
            for (id biObj in bitrates) {
                if (![biObj isKindOfClass:[NSDictionary class]]) continue;
                NSDictionary *bi = (NSDictionary *)biObj;
                NSString *codec = [[TC6SafeStr([bi objectForKey:@"CodecType"], @"") lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                NSDictionary *pa = [bi objectForKey:@"PlayAddr"];
                NSArray *urls = [pa isKindOfClass:[NSDictionary class]] ? [pa objectForKey:@"UrlList"] : nil;
                NSString *u0 = ([urls isKindOfClass:[NSArray class]] && urls.count > 0) ? TC6SafeStr([urls objectAtIndex:0], @"") : @"";
                if (u0.length == 0) continue;
                NSInteger ds = [pa isKindOfClass:[NSDictionary class]] ? TC6SafeInt([pa objectForKey:@"DataSize"]) : 0;
                if ([codec rangeOfString:@"h264"].location != NSNotFound || [codec rangeOfString:@"avc"].location != NSNotFound) {
                    if (bestH264.length == 0 || (ds > 0 && (bestH264Size == 0 || (NSUInteger)ds < bestH264Size))) {
                        bestH264 = u0;
                        bestH264Size = (ds > 0) ? (NSUInteger)ds : 0;
                    }
                } else if (fallbackURL.length == 0) {
                    fallbackURL = u0;
                }
            }
        }
        NSString *play = bestH264.length > 0 ? bestH264 : anyPlay;

        NSMutableArray *parsedImgs = [NSMutableArray array];
        if ([ip isKindOfClass:[NSDictionary class]]) {
            NSArray *imgArr = [ip objectForKey:@"images"];
            if ([imgArr isKindOfClass:[NSArray class]]) {
                for (id imgEntry in imgArr) {
                    if (![imgEntry isKindOfClass:[NSDictionary class]]) continue;
                    NSDictionary *iuDict = [(NSDictionary *)imgEntry objectForKey:@"imageURL"];
                    NSArray *ul = [iuDict isKindOfClass:[NSDictionary class]] ? [iuDict objectForKey:@"urlList"] : nil;
                    if ([ul isKindOfClass:[NSArray class]] && ul.count > 0) {
                        NSString *u = TC6SafeStr([ul objectAtIndex:0], @"");
                        if (u.length > 0) [parsedImgs addObject:u];
                    }
                }
            }
        }
        if (play.length == 0 && parsedImgs.count == 0) continue;

        TC6Video *v = [[TC6Video alloc] init];
        v.videoId = vid;
        v.title = TC6SafeStr([it objectForKey:@"desc"], @"");
        v.playURL = play;
        v.fallbackPlayURL = (fallbackURL.length > 0 && ![fallbackURL isEqualToString:play]) ? fallbackURL : @"";
        v.mediaCookie = mediaCookie ? mediaCookie : @"";
        v.imageURLs = parsedImgs;
        v.duration = [vd isKindOfClass:[NSDictionary class]] ? TC6SafeInt([vd objectForKey:@"duration"]) : 0;
        NSInteger sz = [vd isKindOfClass:[NSDictionary class]] ? TC6SafeInt([vd objectForKey:@"size"]) : 0;
        v.fileSize = bestH264Size > 0 ? bestH264Size : ((sz > 0) ? (NSUInteger)sz : 0);
        v.coverURL = [vd isKindOfClass:[NSDictionary class]]
            ? TC6SafeStr([vd objectForKey:@"cover"], TC6SafeStr([vd objectForKey:@"originCover"], @""))
            : @"";
        if (v.coverURL.length == 0 && parsedImgs.count > 0) v.coverURL = [parsedImgs objectAtIndex:0];

        if ([au isKindOfClass:[NSDictionary class]]) {
            v.authorId = TC6SafeStr([au objectForKey:@"id"], @"");
            v.authorUniqueId = TC6SafeStr([au objectForKey:@"uniqueId"], @"tiktok");
            v.authorNickname = TC6SafeStr([au objectForKey:@"nickname"], v.authorUniqueId);
            v.authorAvatarURL = TC6SafeStr([au objectForKey:@"avatarThumb"], TC6SafeStr([au objectForKey:@"avatarMedium"], @""));
            NSString *rid = TC6SafeStr([au objectForKey:@"roomId"], @"");
            v.authorIsLive = (rid.length > 0 && ![rid isEqualToString:@"0"]);
        } else {
            v.authorUniqueId = @"tiktok";
            v.authorNickname = @"TikTok";
            v.authorAvatarURL = @"";
        }
        if ([mu isKindOfClass:[NSDictionary class]]) {
            v.musicTitle = TC6SafeStr([mu objectForKey:@"title"], @"original sound");
            v.musicAuthor = TC6SafeStr([mu objectForKey:@"authorName"], v.authorNickname);
            v.musicURL = TC6SafeStr([mu objectForKey:@"playUrl"], play);
        } else {
            v.musicTitle = @"original sound";
            v.musicAuthor = v.authorNickname;
            v.musicURL = play;
        }
        if ([st isKindOfClass:[NSDictionary class]]) {
            v.likeCount = TC6SafeDouble([st objectForKey:@"diggCount"]);
            v.commentCount = TC6SafeDouble([st objectForKey:@"commentCount"]);
            v.shareCount = TC6SafeDouble([st objectForKey:@"shareCount"]);
            v.playCount = TC6SafeDouble([st objectForKey:@"playCount"]);
        }
        [out addObject:v];
    }
    return out;
}

@interface TC6TikTokAPI ()
@property (nonatomic, strong) NSMutableArray *seenOrder;
@property (nonatomic, strong) NSMutableSet *seenVideoIds;
@property (nonatomic, assign) CFAbsoluteTime lastTikWMTime;
@property (nonatomic, assign) NSUInteger regionRotateCursor;
@property (nonatomic, copy) NSString *cachedTTWid;
@property (nonatomic, strong) NSMutableDictionary *liveStatusCache;
@end

@implementation TC6TikTokAPI

+ (TC6TikTokAPI *)sharedAPI {
    static TC6TikTokAPI *sAPI = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sAPI = [[TC6TikTokAPI alloc] init];
    });
    return sAPI;
}

- (id)init {
    self = [super init];
    if (self) {
        self.seenOrder = [NSMutableArray array];
        self.seenVideoIds = [NSMutableSet set];
        self.liveStatusCache = [NSMutableDictionary dictionary];
        self.lastTikWMTime = 0.0;
        self.regionRotateCursor = (NSUInteger)(arc4random() % 6);
        NSArray *saved = [[NSUserDefaults standardUserDefaults] objectForKey:@"TC6SeenVideoIds_v1"];
        if ([saved isKindOfClass:[NSArray class]]) {
            for (id item in saved) {
                if ([item isKindOfClass:[NSString class]] && ((NSString *)item).length > 0) {
                    [self.seenOrder addObject:item];
                    [self.seenVideoIds addObject:item];
                }
            }
        }
    }
    return self;
}

- (void)persistSeenVideoIds {
    while (self.seenOrder.count > 400) {
        NSString *oldest = [self.seenOrder objectAtIndex:0];
        [self.seenOrder removeObjectAtIndex:0];
        [self.seenVideoIds removeObject:oldest];
    }
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:self.seenOrder forKey:@"TC6SeenVideoIds_v1"];
    [ud synchronize];
}

- (void)performPacedTikWMGET:(NSString *)urlString completion:(void (^)(TC6HTTPResponse *resp))completion {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    double elapsed = now - self.lastTikWMTime;
    double delay = (elapsed < 1.65) ? (1.65 - elapsed) : 0.0;
    self.lastTikWMTime = now + delay;

    NSDictionary *hdr = [NSDictionary dictionaryWithObject:@"application/json" forKey:@"Accept"];
    void (^runBlock)(void) = ^{
        TC6NetRequestAsync(urlString, @"GET", hdr, nil, completion);
    };
    if (delay > 0.02) {
        int32_t delayMs = (int32_t)(delay * 1000.0);
        dispatch_time_t when = dispatch_time(DISPATCH_TIME_NOW, (int64_t)delayMs * (int64_t)NSEC_PER_MSEC);
        dispatch_after(when, dispatch_get_main_queue(), runBlock);
    } else {
        runBlock();
    }
}

- (NSArray *)shuffleArray:(NSArray *)arr {
    if (arr.count <= 1) return arr;
    NSMutableArray *m = [NSMutableArray arrayWithArray:arr];
    for (NSUInteger i = m.count - 1; i > 0; i--) {
        NSUInteger j = (NSUInteger)(arc4random() % (u_int32_t)(i + 1));
        if (i != j) [m exchangeObjectAtIndex:i withObjectAtIndex:j];
    }
    return m;
}

- (NSArray *)filterUnseenVideos:(NSArray *)rawVideos {
    NSMutableArray *fresh = [NSMutableArray arrayWithCapacity:rawVideos.count];
    BOOL addedAny = NO;
    for (TC6Video *v in rawVideos) {
        if (v.videoId.length > 0 && [self.seenVideoIds containsObject:v.videoId]) continue;
        if (v.videoId.length > 0) {
            [self.seenVideoIds addObject:v.videoId];
            [self.seenOrder addObject:v.videoId];
            addedAny = YES;
        }
        [fresh addObject:v];
    }
    if (addedAny) [self persistSeenVideoIds];
    return [self shuffleArray:fresh];
}

- (void)fetchFeedAttempt:(NSInteger)attempt
                tabIndex:(NSInteger)tabIndex
                  region:(NSString *)region
              isLoadMore:(BOOL)isLoadMore
              completion:(void (^)(NSArray *videos, NSString *errorMsg))completion {
    NSString *reg = (region.length == 2) ? region : @"VN";
    // Attempt 0 & 1: user's chosen region. Attempt 2: rotate to another lively region if current pool was all seen!
    NSString *effectiveReg = reg;
    if (attempt >= 2) {
        NSArray *pool = [NSArray arrayWithObjects:@"VN", @"US", @"JP", @"KR", @"TH", @"ID", @"GB", nil];
        for (NSUInteger step = 0; step < pool.count; step++) {
            self.regionRotateCursor = (self.regionRotateCursor + 1) % pool.count;
            NSString *cand = [pool objectAtIndex:self.regionRotateCursor];
            if (![cand isEqualToString:reg]) {
                effectiveReg = cand;
                break;
            }
        }
    }
    NSInteger count = (attempt == 0) ? 24 : 30;
    NSString *url = [NSString stringWithFormat:@"https://www.tikwm.com/api/feed/list?region=%@&count=%ld",
                     effectiveReg, (long)count];

    __weak TC6TikTokAPI *weakSelf = self;
    [self performPacedTikWMGET:url completion:^(TC6HTTPResponse *resp) {
        TC6TikTokAPI *strongSelf = weakSelf;
        if (!strongSelf) return;

        NSArray *parsed = nil;
        if (resp.statusCode == 200 && resp.body.length > 20) {
            id json = [NSJSONSerialization JSONObjectWithData:resp.body options:0 error:nil];
            if ([json isKindOfClass:[NSDictionary class]]) {
                parsed = TC6ParseTikWMVideos([(NSDictionary *)json objectForKey:@"data"]);
            }
        }

        NSArray *fresh = parsed.count > 0 ? [strongSelf filterUnseenVideos:parsed] : [NSArray array];
        if (fresh.count > 0) {
            if (completion) completion(fresh, nil);
            return;
        }

        // Retry with pacing if rate-limited or all videos were already seen
        if (attempt < 2) {
            [strongSelf fetchFeedAttempt:(attempt + 1) tabIndex:tabIndex region:reg isLoadMore:isLoadMore completion:completion];
            return;
        }

        // Last resort: prune only the oldest half of history and return shuffled batch
        if (parsed.count > 0) {
            NSUInteger half = strongSelf.seenOrder.count / 2;
            for (NSUInteger k = 0; k < half && strongSelf.seenOrder.count > 0; k++) {
                NSString *oldId = [strongSelf.seenOrder objectAtIndex:0];
                [strongSelf.seenOrder removeObjectAtIndex:0];
                [strongSelf.seenVideoIds removeObject:oldId];
            }
            [strongSelf persistSeenVideoIds];
            if (completion) completion([strongSelf shuffleArray:parsed], nil);
            return;
        }

        NSString *msg = resp.errorMessage.length > 0 ? resp.errorMessage
            : [NSString stringWithFormat:@"Feed error (HTTP %ld)", (long)resp.statusCode];
        if (completion) completion([NSArray array], msg);
    }];
}

- (void)fetchDirectTikTokSSRBatch:(NSInteger)burstCount
                         tabIndex:(NSInteger)tabIndex
                           region:(NSString *)region
                       completion:(void (^)(NSArray *videos, NSString *errorMsg))completion {
    NSString *sid = [[TC6Config sharedConfig] sessionId];
    NSString *ttwid = self.cachedTTWid ? [self.cachedTTWid copy] : @"";
    NSString *acceptLang = [region isEqualToString:@"VN"] ? @"vi-VN,vi;q=0.9,en;q=0.8" : @"en-US,en;q=0.9";
    NSString *pageURL = @"https://www.tiktok.com/foryou";
    if (tabIndex == 0) pageURL = @"https://www.tiktok.com/following";
    else if (tabIndex == 1) pageURL = @"https://www.tiktok.com/friends";

    __weak TC6TikTokAPI *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSMutableArray *collected = [NSMutableArray array];
        NSMutableSet *batchIds = [NSMutableSet set];
        NSString *curTTWid = ttwid;
        NSString *lastErr = nil;

        for (NSInteger b = 0; b < burstCount; b++) {
            NSMutableDictionary *hdr = [NSMutableDictionary dictionary];
            [hdr setObject:acceptLang forKey:@"Accept-Language"];
            NSMutableArray *ckParts = [NSMutableArray array];
            if (sid.length > 8) [ckParts addObject:[NSString stringWithFormat:@"sessionid=%@", sid]];
            if (curTTWid.length > 8) [ckParts addObject:[NSString stringWithFormat:@"ttwid=%@", curTTWid]];
            if (ckParts.count > 0) {
                [hdr setObject:[ckParts componentsJoinedByString:@"; "] forKey:@"Cookie"];
            }

            TC6HTTPResponse *resp = TC6NetRequestSync(pageURL, @"GET", hdr, nil, 3);
            if (resp.statusCode != 200 || resp.body.length < 1000) {
                lastErr = resp.errorMessage ? resp.errorMessage : [NSString stringWithFormat:@"TikTok SSR HTTP %ld", (long)resp.statusCode];
                break;
            }
            NSString *newTTWid = TC6ExtractCookieValue(resp.setCookies, @"ttwid");
            if (newTTWid.length > 8) curTTWid = newTTWid;
            NSString *mediaCookie = TC6JoinCookies(resp.setCookies, sid);

            NSString *html = [[NSString alloc] initWithData:resp.body encoding:NSUTF8StringEncoding];
            NSString *marker = @"id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\"";
            NSRange rStart = [html rangeOfString:marker];
            if (rStart.location == NSNotFound) break;
            NSRange rGt = [html rangeOfString:@">" options:0 range:NSMakeRange(rStart.location, html.length - rStart.location)];
            if (rGt.location == NSNotFound) break;
            NSUInteger jStart = rGt.location + 1;
            NSRange rEnd = [html rangeOfString:@"</script>" options:0 range:NSMakeRange(jStart, html.length - jStart)];
            if (rEnd.location == NSNotFound) break;

            NSString *jsonStr = [html substringWithRange:NSMakeRange(jStart, rEnd.location - jStart)];
            NSData *jd = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
            id obj = [NSJSONSerialization JSONObjectWithData:jd options:0 error:nil];
            if (![obj isKindOfClass:[NSDictionary class]]) break;
            NSDictionary *scope = [(NSDictionary *)obj objectForKey:@"__DEFAULT_SCOPE__"];
            NSArray *items = nil;
            if ([scope isKindOfClass:[NSDictionary class]]) {
                if (tabIndex == 2) {
                    NSDictionary *fyp = [scope objectForKey:@"webapp.foryou.video"];
                    items = [fyp isKindOfClass:[NSDictionary class]] ? [fyp objectForKey:@"itemList"] : nil;
                } else {
                    // Look specifically for Following / Friends SSR itemList (never fake with For You!)
                    for (NSString *k in scope) {
                        if ([k isEqualToString:@"webapp.foryou.video"]) continue;
                        id val = [scope objectForKey:k];
                        if (![val isKindOfClass:[NSDictionary class]]) continue;
                        id cand = [(NSDictionary *)val objectForKey:@"itemList"];
                        if ([cand isKindOfClass:[NSArray class]] && [(NSArray *)cand count] > 0) {
                            items = (NSArray *)cand;
                            break;
                        }
                    }
                }
            }
            NSArray *parsed = TC6ParseTikTokSSRItems(items, mediaCookie);
            for (TC6Video *v in parsed) {
                if (v.videoId.length > 0 && ![batchIds containsObject:v.videoId]) {
                    [batchIds addObject:v.videoId];
                    [collected addObject:v];
                }
            }
            if (parsed.count == 0) break;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            TC6TikTokAPI *strongSelf = weakSelf;
            if (!strongSelf) return;
            if (curTTWid.length > 8) strongSelf.cachedTTWid = curTTWid;
            NSArray *fresh = collected.count > 0 ? [strongSelf filterUnseenVideos:collected] : [NSArray array];
            if (fresh.count == 0 && collected.count > 0) fresh = collected;
            if (completion) completion(fresh, fresh.count > 0 ? nil : lastErr);
        });
    });
}

- (void)fetchFeedForTab:(NSInteger)tabIndex
                 region:(NSString *)region
             isLoadMore:(BOOL)isLoadMore
             completion:(void (^)(NSArray *videos, NSString *errorMsg))completion {
    if (tabIndex == 0 || tabIndex == 1) {
        // Following / Friends: try real tiktok.com/following or /friends SSR ONLY (never fake with For You!)
        NSString *tabName = (tabIndex == 1) ? @"Friends" : @"Following";
        [self fetchDirectTikTokSSRBatch:1 tabIndex:tabIndex region:region completion:^(NSArray *vids, NSString *errMsg) {
            if (vids.count > 0) {
                if (completion) completion(vids, nil);
            } else {
                NSString *msg = [NSString stringWithFormat:@"TikTok ch\u01b0a cho t\u1ea3i tr\u1ef1c ti\u1ebfp danh s\u00e1ch %@ (API c\u1ea7n ch\u1eef k\u00fd X-Bogus).\nH\u00e3y d\u00f9ng tab For You ho\u1eb7c Discover nh\u00e9.", tabName];
                if (completion) completion([NSArray array], msg);
            }
        }];
        return;
    }

    TC6Config *cfg = [TC6Config sharedConfig];
    BOOL wantDirect = (cfg.feedSourceMode == 1) || (cfg.feedSourceMode == 0 && [cfg isSignedIn]);
    if (wantDirect) {
        NSInteger bursts = isLoadMore ? 2 : 3;
        __weak TC6TikTokAPI *weakSelf = self;
        [self fetchDirectTikTokSSRBatch:bursts tabIndex:2 region:region completion:^(NSArray *vids, NSString *errMsg) {
            TC6TikTokAPI *strongSelf = weakSelf;
            if (!strongSelf) return;
            if (vids.count > 0) {
                if (completion) completion(vids, nil);
            } else {
                // Automatic seamless fallback to TikWM if TikTok SSR is rate-limited/captcha
                [strongSelf fetchFeedAttempt:0 tabIndex:tabIndex region:region isLoadMore:isLoadMore completion:completion];
            }
        }];
        return;
    }
    [self fetchFeedAttempt:0 tabIndex:tabIndex region:region isLoadMore:isLoadMore completion:completion];
}

- (void)fetchCommentsForVideoId:(NSString *)videoId
                         cursor:(NSInteger)cursor
                     completion:(void (^)(NSArray *comments, NSInteger nextCursor, BOOL hasMore, NSString *errorMsg))completion {
    if (videoId.length == 0) {
        if (completion) completion([NSArray array], 0, NO, @"Empty video ID");
        return;
    }
    NSString *sid = [[TC6Config sharedConfig] sessionId];
    NSString *ttwid = self.cachedTTWid ? [self.cachedTTWid copy] : @"";

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSMutableArray *parsed = [NSMutableArray array];
        NSInteger nextCur = cursor + 20;
        BOOL hasMore = NO;
        NSString *errMsg = nil;

        // 1. Direct official TikTok comment API first!
        NSString *directURL = [NSString stringWithFormat:@"https://www.tiktok.com/api/comment/list/?aid=1988&aweme_id=%@&count=20&cursor=%ld",
                               TC6PercentEncode(videoId), (long)cursor];
        NSMutableDictionary *hdr = [NSMutableDictionary dictionary];
        [hdr setObject:@"https://www.tiktok.com/" forKey:@"Referer"];
        [hdr setObject:@"application/json" forKey:@"Accept"];
        NSMutableArray *ck = [NSMutableArray array];
        if (sid.length > 8) [ck addObject:[NSString stringWithFormat:@"sessionid=%@", sid]];
        if (ttwid.length > 8) [ck addObject:[NSString stringWithFormat:@"ttwid=%@", ttwid]];
        if (ck.count > 0) [hdr setObject:[ck componentsJoinedByString:@"; "] forKey:@"Cookie"];

        TC6HTTPResponse *r1 = TC6NetRequestSync(directURL, @"GET", hdr, nil, 3);
        if (r1.statusCode == 200 && r1.body.length > 20) {
            id obj = [NSJSONSerialization JSONObjectWithData:r1.body options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSDictionary *d = (NSDictionary *)obj;
                NSArray *cmts = [d objectForKey:@"comments"];
                if ([cmts isKindOfClass:[NSArray class]] && cmts.count > 0) {
                    nextCur = TC6SafeInt([d objectForKey:@"cursor"]);
                    if (nextCur <= cursor) nextCur = cursor + (NSInteger)cmts.count;
                    hasMore = (TC6SafeInt([d objectForKey:@"has_more"]) != 0);
                    for (id cObj in cmts) {
                        if (![cObj isKindOfClass:[NSDictionary class]]) continue;
                        NSDictionary *cd = (NSDictionary *)cObj;
                        NSString *txt = TC6SafeStr([cd objectForKey:@"text"], @"");
                        if (txt.length == 0) continue;
                        TC6Comment *c = [[TC6Comment alloc] init];
                        c.commentId = TC6SafeStr([cd objectForKey:@"cid"], @"");
                        c.text = txt;
                        c.likeCount = TC6SafeDouble([cd objectForKey:@"digg_count"]);
                        c.replyCount = TC6SafeInt([cd objectForKey:@"reply_comment_total"]);
                        c.createTime = TC6SafeDouble([cd objectForKey:@"create_time"]);
                        NSDictionary *u = [cd objectForKey:@"user"];
                        if ([u isKindOfClass:[NSDictionary class]]) {
                            c.authorName = TC6SafeStr([u objectForKey:@"nickname"], TC6SafeStr([u objectForKey:@"unique_id"], @"User"));
                            NSDictionary *at = [u objectForKey:@"avatar_thumb"];
                            NSArray *ul = [at isKindOfClass:[NSDictionary class]] ? [at objectForKey:@"url_list"] : nil;
                            if ([ul isKindOfClass:[NSArray class]] && ul.count > 0) {
                                c.authorAvatarURL = TC6SafeStr([ul objectAtIndex:0], @"");
                            }
                        } else {
                            c.authorName = @"TikTok User";
                        }
                        [parsed addObject:c];
                    }
                }
            }
        }

        // 2. Fallback to TikWM comment API if direct returned 0 items
        if (parsed.count == 0 && cursor == 0) {
            NSString *fbURL = [NSString stringWithFormat:@"https://www.tikwm.com/api/comment/list?url=https://www.tiktok.com/@a/video/%@&count=20",
                               TC6PercentEncode(videoId)];
            TC6HTTPResponse *r2 = TC6NetRequestSync(fbURL, @"GET", nil, nil, 2);
            if (r2.statusCode == 200 && r2.body.length > 20) {
                id obj = [NSJSONSerialization JSONObjectWithData:r2.body options:0 error:nil];
                if ([obj isKindOfClass:[NSDictionary class]]) {
                    NSDictionary *data = [(NSDictionary *)obj objectForKey:@"data"];
                    NSArray *cmts = [data isKindOfClass:[NSDictionary class]] ? [data objectForKey:@"comments"] : nil;
                    if ([cmts isKindOfClass:[NSArray class]]) {
                        for (id cObj in cmts) {
                            if (![cObj isKindOfClass:[NSDictionary class]]) continue;
                            NSDictionary *cd = (NSDictionary *)cObj;
                            NSString *txt = TC6SafeStr([cd objectForKey:@"text"], @"");
                            if (txt.length == 0) continue;
                            TC6Comment *c = [[TC6Comment alloc] init];
                            c.commentId = TC6SafeStr([cd objectForKey:@"id"], @"");
                            c.text = txt;
                            c.likeCount = TC6SafeDouble([cd objectForKey:@"digg_count"]);
                            c.replyCount = TC6SafeInt([cd objectForKey:@"reply_total"]);
                            c.createTime = TC6SafeDouble([cd objectForKey:@"create_time"]);
                            NSDictionary *u = [cd objectForKey:@"user"];
                            if ([u isKindOfClass:[NSDictionary class]]) {
                                c.authorName = TC6SafeStr([u objectForKey:@"nickname"], TC6SafeStr([u objectForKey:@"unique_id"], @"User"));
                                c.authorAvatarURL = TC6NormalizeTikWMURL(TC6SafeStr([u objectForKey:@"avatar"], @""));
                            } else {
                                c.authorName = @"TikTok User";
                            }
                            [parsed addObject:c];
                        }
                    }
                }
            }
            if (parsed.count == 0) {
                errMsg = r1.errorMessage.length > 0 ? r1.errorMessage : @"Ch\u01b0a c\u00f3 b\u00ecnh lu\u1eadn n\u00e0o.";
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(parsed, nextCur, hasMore, errMsg);
        });
    });
}

- (void)fetchRepliesForVideoId:(NSString *)videoId
                     commentId:(NSString *)commentId
                    completion:(void (^)(NSArray *replies, NSString *errorMsg))completion {
    if (videoId.length == 0 || commentId.length == 0) {
        if (completion) completion([NSArray array], @"Missing ID");
        return;
    }
    NSString *sid = [[TC6Config sharedConfig] sessionId];
    NSString *ttwid = self.cachedTTWid ? [self.cachedTTWid copy] : @"";

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSMutableArray *parsed = [NSMutableArray array];
        NSString *url = [NSString stringWithFormat:@"https://www.tiktok.com/api/comment/list/reply/?aid=1988&item_id=%@&comment_id=%@&count=15&cursor=0",
                         TC6PercentEncode(videoId), TC6PercentEncode(commentId)];
        NSMutableDictionary *hdr = [NSMutableDictionary dictionary];
        [hdr setObject:@"https://www.tiktok.com/" forKey:@"Referer"];
        [hdr setObject:@"application/json" forKey:@"Accept"];
        NSMutableArray *ck = [NSMutableArray array];
        if (sid.length > 8) [ck addObject:[NSString stringWithFormat:@"sessionid=%@", sid]];
        if (ttwid.length > 8) [ck addObject:[NSString stringWithFormat:@"ttwid=%@", ttwid]];
        if (ck.count > 0) [hdr setObject:[ck componentsJoinedByString:@"; "] forKey:@"Cookie"];

        TC6HTTPResponse *r = TC6NetRequestSync(url, @"GET", hdr, nil, 3);
        if (r.statusCode == 200 && r.body.length > 20) {
            id obj = [NSJSONSerialization JSONObjectWithData:r.body options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSArray *cmts = [(NSDictionary *)obj objectForKey:@"comments"];
                if ([cmts isKindOfClass:[NSArray class]]) {
                    for (id cObj in cmts) {
                        if (![cObj isKindOfClass:[NSDictionary class]]) continue;
                        NSDictionary *cd = (NSDictionary *)cObj;
                        NSString *txt = TC6SafeStr([cd objectForKey:@"text"], @"");
                        if (txt.length == 0) continue;
                        TC6Comment *c = [[TC6Comment alloc] init];
                        c.commentId = TC6SafeStr([cd objectForKey:@"cid"], @"");
                        c.text = txt;
                        c.likeCount = TC6SafeDouble([cd objectForKey:@"digg_count"]);
                        c.createTime = TC6SafeDouble([cd objectForKey:@"create_time"]);
                        c.isReply = YES;
                        NSDictionary *u = [cd objectForKey:@"user"];
                        if ([u isKindOfClass:[NSDictionary class]]) {
                            c.authorName = TC6SafeStr([u objectForKey:@"nickname"], TC6SafeStr([u objectForKey:@"unique_id"], @"User"));
                            NSDictionary *at = [u objectForKey:@"avatar_thumb"];
                            NSArray *ul = [at isKindOfClass:[NSDictionary class]] ? [at objectForKey:@"url_list"] : nil;
                            if ([ul isKindOfClass:[NSArray class]] && ul.count > 0) {
                                c.authorAvatarURL = TC6SafeStr([ul objectAtIndex:0], @"");
                            }
                        } else {
                            c.authorName = @"TikTok User";
                        }
                        [parsed addObject:c];
                    }
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(parsed, parsed.count > 0 ? nil : r.errorMessage);
        });
    });
}

- (void)searchUsersWithKeyword:(NSString *)keyword
                    completion:(void (^)(NSArray *users, NSString *errorMsg))completion {
    NSString *clean = [keyword stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([clean hasPrefix:@"@"]) clean = [clean substringFromIndex:1];
    if (clean.length == 0) {
        if (completion) completion([NSArray array], nil);
        return;
    }
    NSString *url = [NSString stringWithFormat:@"https://www.tikwm.com/api/user/search?keywords=%@&count=12",
                     TC6PercentEncode(clean)];
    TC6NetRequestAsync(url, @"GET", nil, nil, ^(TC6HTTPResponse *resp) {
        NSMutableArray *users = [NSMutableArray array];
        if (resp.statusCode == 200 && resp.body.length > 20) {
            id json = [NSJSONSerialization JSONObjectWithData:resp.body options:0 error:nil];
            if ([json isKindOfClass:[NSDictionary class]]) {
                NSDictionary *data = [(NSDictionary *)json objectForKey:@"data"];
                NSArray *ul = [data isKindOfClass:[NSDictionary class]] ? [data objectForKey:@"user_list"] : nil;
                if ([ul isKindOfClass:[NSArray class]]) {
                    for (id item in ul) {
                        if (![item isKindOfClass:[NSDictionary class]]) continue;
                        NSDictionary *u = [(NSDictionary *)item objectForKey:@"user"];
                        if (![u isKindOfClass:[NSDictionary class]]) u = (NSDictionary *)item;
                        NSString *uid = TC6SafeStr([u objectForKey:@"unique_id"], TC6SafeStr([u objectForKey:@"uniqueId"], @""));
                        if (uid.length == 0) continue;
                        TC6UserResult *ur = [[TC6UserResult alloc] init];
                        ur.uniqueId = uid;
                        ur.nickname = TC6SafeStr([u objectForKey:@"nickname"], uid);
                        ur.avatarURL = TC6SafeStr([u objectForKey:@"avatar_thumb"],
                                                  TC6SafeStr([u objectForKey:@"avatarMedium"], @""));
                        if ([u objectForKey:@"avatar_thumb"] && [[u objectForKey:@"avatar_thumb"] isKindOfClass:[NSDictionary class]]) {
                            NSArray *urls = [[u objectForKey:@"avatar_thumb"] objectForKey:@"url_list"];
                            if ([urls isKindOfClass:[NSArray class]] && urls.count > 0) {
                                ur.avatarURL = TC6SafeStr([urls objectAtIndex:0], @"");
                            }
                        }
                        ur.followerCount = TC6SafeDouble([u objectForKey:@"follower_count"]);
                        [users addObject:ur];
                    }
                }
            }
        }
        if (completion) completion(users, users.count > 0 ? nil : resp.errorMessage);
    });
}

static id TC6ExtractScriptJSON(NSString *html, NSString *marker);

static NSString *TC6MakeTagSlug(NSString *input) {
    if (input.length == 0) return @"";
    NSMutableString *m = [NSMutableString stringWithString:input];
    CFStringTransform((__bridge CFMutableStringRef)m, NULL, kCFStringTransformStripDiacritics, false);
    NSString *low = [[m lowercaseString] stringByReplacingOccurrencesOfString:@"\u0111" withString:@"d"];
    NSMutableString *slug = [NSMutableString stringWithCapacity:low.length];
    for (NSUInteger i = 0; i < low.length; i++) {
        unichar ch = [low characterAtIndex:i];
        if ((ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')) {
            [slug appendFormat:@"%c", (char)ch];
        }
    }
    return slug;
}

- (void)fetchSearchSuggestionsForKeyword:(NSString *)keyword
                              completion:(void (^)(NSArray *suggestions))completion {
    NSString *clean = [keyword stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length == 0) {
        if (completion) completion([NSArray array]);
        return;
    }
    NSString *url = [NSString stringWithFormat:@"https://www.tiktok.com/api/search/general/preview/?aid=1988&keyword=%@",
                     TC6PercentEncode(clean)];
    NSDictionary *hdr = [NSDictionary dictionaryWithObject:@"https://www.tiktok.com/" forKey:@"Referer"];
    TC6NetRequestAsync(url, @"GET", hdr, nil, ^(TC6HTTPResponse *resp) {
        NSMutableArray *out = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        if (resp.statusCode == 200 && resp.body.length > 20) {
            id obj = [NSJSONSerialization JSONObjectWithData:resp.body options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSArray *sl = [(NSDictionary *)obj objectForKey:@"sug_list"];
                if ([sl isKindOfClass:[NSArray class]]) {
                    for (id item in sl) {
                        if (![item isKindOfClass:[NSDictionary class]]) continue;
                        NSString *c = TC6SafeStr([(NSDictionary *)item objectForKey:@"content"], @"");
                        c = [c stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                        if (c.length > 0 && ![seen containsObject:[c lowercaseString]]) {
                            [seen addObject:[c lowercaseString]];
                            [out addObject:c];
                            if (out.count >= 10) break;
                        }
                    }
                }
            }
        }
        if (completion) completion(out);
    });
}

- (void)searchVideosWithKeyword:(NSString *)keyword
                     completion:(void (^)(NSArray *videos, NSString *errorMsg))completion {
    NSString *clean = [keyword stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while ([clean hasPrefix:@"#"] || [clean hasPrefix:@"@"]) {
        clean = [[clean substringFromIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if (clean.length == 0) {
        if (completion) completion([NSArray array], nil);
        return;
    }
    __weak TC6TikTokAPI *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        TC6TikTokAPI *strongSelf = weakSelf;
        if (!strongSelf) return;
        NSMutableArray *results = [NSMutableArray array];
        NSString *err = nil;

        // Helper block: polite TikWM pacing
        void (^paceTikWM)(void) = ^{
            @synchronized(strongSelf) {
                CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
                CFAbsoluteTime wait = 1.65 - (now - strongSelf.lastTikWMTime);
                if (wait > 0.05 && wait < 3.0) usleep((useconds_t)(wait * 1000000.0));
                strongSelf.lastTikWMTime = CFAbsoluteTimeGetCurrent();
            }
        };

        // 1. TikWM challenge/search -> challenge/posts (ZERO Cloudflare, full playable H.264 URLs!)
        NSString *cid = nil;
        NSString *csURL = [NSString stringWithFormat:@"https://www.tikwm.com/api/challenge/search?keywords=%@&count=4",
                           TC6PercentEncode(clean)];
        paceTikWM();
        TC6HTTPResponse *rCS = TC6NetRequestSync(csURL, @"GET", nil, nil, 3);
        if (rCS.statusCode == 200 && rCS.body.length > 20) {
            id j = [NSJSONSerialization JSONObjectWithData:rCS.body options:0 error:nil];
            if ([j isKindOfClass:[NSDictionary class]]) {
                NSDictionary *d = [(NSDictionary *)j objectForKey:@"data"];
                NSArray *cl = [d isKindOfClass:[NSDictionary class]] ? [d objectForKey:@"challenge_list"] : nil;
                if ([cl isKindOfClass:[NSArray class]] && cl.count > 0) {
                    NSDictionary *first = [cl objectAtIndex:0];
                    if ([first isKindOfClass:[NSDictionary class]]) {
                        cid = TC6SafeStr([first objectForKey:@"id"], @"");
                    }
                }
            }
        }

        if (cid.length > 0) {
            NSString *cpURL = [NSString stringWithFormat:@"https://www.tikwm.com/api/challenge/posts?challenge_id=%@&count=16&cursor=0",
                               TC6PercentEncode(cid)];
            paceTikWM();
            TC6HTTPResponse *rCP = TC6NetRequestSync(cpURL, @"GET", nil, nil, 3);
            if (rCP.statusCode == 200 && rCP.body.length > 20) {
                id j = [NSJSONSerialization JSONObjectWithData:rCP.body options:0 error:nil];
                if ([j isKindOfClass:[NSDictionary class]]) {
                    NSDictionary *d = [(NSDictionary *)j objectForKey:@"data"];
                    NSArray *vids = [d isKindOfClass:[NSDictionary class]] ? [d objectForKey:@"videos"] : nil;
                    NSArray *parsed = TC6ParseTikWMVideos(vids);
                    if (parsed.count > 0) [results addObjectsFromArray:parsed];
                }
            }
        }

        // 2. Direct TikTok embed/tag/<slug> fallback (official tiktok.com, ZERO Cloudflare!)
        if (results.count == 0) {
            NSString *slug = TC6MakeTagSlug(clean);
            if (slug.length > 0) {
                NSString *tagURL = [NSString stringWithFormat:@"https://www.tiktok.com/embed/tag/%@", TC6PercentEncode(slug)];
                TC6HTTPResponse *rTag = TC6NetRequestSync(tagURL, @"GET", nil, nil, 3);
                if (rTag.statusCode == 200 && rTag.body.length > 500) {
                    NSString *html = [[NSString alloc] initWithData:rTag.body encoding:NSUTF8StringEncoding];
                    id obj = TC6ExtractScriptJSON(html, @"id=\"__FRONTITY_CONNECT_STATE__\"");
                    if ([obj isKindOfClass:[NSDictionary class]]) {
                        NSDictionary *src = [(NSDictionary *)obj objectForKey:@"source"];
                        NSDictionary *sdata = [src isKindOfClass:[NSDictionary class]] ? [src objectForKey:@"data"] : nil;
                        if ([sdata isKindOfClass:[NSDictionary class]]) {
                            for (NSString *k in sdata) {
                                NSDictionary *entry = [sdata objectForKey:k];
                                if (![entry isKindOfClass:[NSDictionary class]]) continue;
                                NSArray *vlist = [entry objectForKey:@"videoList"];
                                if (![vlist isKindOfClass:[NSArray class]]) continue;
                                for (id vObj in vlist) {
                                    if (![vObj isKindOfClass:[NSDictionary class]]) continue;
                                    NSDictionary *vd = (NSDictionary *)vObj;
                                    NSString *vid = TC6SafeStr([vd objectForKey:@"id"], @"");
                                    if (vid.length == 0) continue;
                                    TC6Video *cv = [[TC6Video alloc] init];
                                    cv.videoId = vid;
                                    cv.title = TC6SafeStr([vd objectForKey:@"desc"], @"");
                                    cv.coverURL = TC6SafeStr([vd objectForKey:@"coverUrl"], TC6SafeStr([vd objectForKey:@"originCoverUrl"], @""));
                                    cv.playCount = TC6SafeDouble([vd objectForKey:@"playCount"]);
                                    cv.likeCount = TC6SafeDouble([vd objectForKey:@"likesCount"]);
                                    cv.authorUniqueId = TC6SafeStr([vd objectForKey:@"authorUniqueId"], @"tiktok");
                                    cv.authorNickname = TC6SafeStr([vd objectForKey:@"authorNickname"], cv.authorUniqueId);
                                    [results addObject:cv];
                                }
                            }
                        }
                    }
                }
            }
        }

        if (results.count == 0) {
            err = @"Kh\u00f4ng t\u00ecm th\u1ea5y video ph\u00f9 h\u1ee3p. Th\u1eed t\u1eeb kh\u00f3a ng\u1eafn h\u01a1n nh\u00e9.";
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(results, results.count > 0 ? nil : err);
        });
    });
}

- (void)fetchLiveRoomForUser:(NSString *)uniqueId
                  completion:(void (^)(TC6LiveRoom *room, NSString *errorMsg))completion {
    NSString *clean = [uniqueId stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([clean hasPrefix:@"@"]) clean = [clean substringFromIndex:1];
    if (clean.length == 0) {
        if (completion) completion(nil, @"Empty username");
        return;
    }
    NSString *sid = [[TC6Config sharedConfig] sessionId];
    __weak TC6TikTokAPI *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSString *url = [NSString stringWithFormat:@"https://www.tiktok.com/api-live/user/room/?aid=1988&sourceType=54&uniqueId=%@",
                         TC6PercentEncode(clean)];
        NSMutableDictionary *hdr = [NSMutableDictionary dictionary];
        [hdr setObject:@"https://www.tiktok.com/" forKey:@"Referer"];
        if (sid.length > 8) [hdr setObject:[NSString stringWithFormat:@"sessionid=%@", sid] forKey:@"Cookie"];

        TC6HTTPResponse *resp = TC6NetRequestSync(url, @"GET", hdr, nil, 3);
        TC6LiveRoom *room = nil;
        NSString *err = nil;
        if (resp.statusCode == 200 && resp.body.length > 40) {
            id obj = [NSJSONSerialization JSONObjectWithData:resp.body options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSDictionary *data = [(NSDictionary *)obj objectForKey:@"data"];
                NSDictionary *u = [data isKindOfClass:[NSDictionary class]] ? [data objectForKey:@"user"] : nil;
                NSDictionary *lr = [data isKindOfClass:[NSDictionary class]] ? [data objectForKey:@"liveRoom"] : nil;
                if ([lr isKindOfClass:[NSDictionary class]]) {
                    NSInteger st = TC6SafeInt([lr objectForKey:@"status"]);
                    room = [[TC6LiveRoom alloc] init];
                    room.uniqueId = [u isKindOfClass:[NSDictionary class]] ? TC6SafeStr([u objectForKey:@"uniqueId"], clean) : clean;
                    room.nickname = [u isKindOfClass:[NSDictionary class]] ? TC6SafeStr([u objectForKey:@"nickname"], room.uniqueId) : clean;
                    room.avatarURL = [u isKindOfClass:[NSDictionary class]] ? TC6SafeStr([u objectForKey:@"avatarMedium"], TC6SafeStr([u objectForKey:@"avatarThumb"], @"")) : @"";
                    room.title = TC6SafeStr([lr objectForKey:@"title"], @"");
                    room.coverURL = TC6SafeStr([lr objectForKey:@"coverUrl"], TC6SafeStr([lr objectForKey:@"squareCoverImg"], @""));
                    NSDictionary *lstats = [lr objectForKey:@"liveRoomStats"];
                    room.viewerCount = [lstats isKindOfClass:[NSDictionary class]] ? TC6SafeDouble([lstats objectForKey:@"userCount"]) : 0.0;
                    room.isLive = (st == 2);

                    NSDictionary *sd = [lr objectForKey:@"streamData"];
                    NSDictionary *pullData = [sd isKindOfClass:[NSDictionary class]] ? [sd objectForKey:@"pull_data"] : nil;
                    NSString *streamDataStr = [pullData isKindOfClass:[NSDictionary class]] ? TC6SafeStr([pullData objectForKey:@"stream_data"], @"") : @"";
                    if (streamDataStr.length > 10) {
                        NSData *sdd = [streamDataStr dataUsingEncoding:NSUTF8StringEncoding];
                        id pjson = sdd ? [NSJSONSerialization JSONObjectWithData:sdd options:0 error:nil] : nil;
                        NSDictionary *qdata = [pjson isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)pjson objectForKey:@"data"] : nil;
                        if ([qdata isKindOfClass:[NSDictionary class]]) {
                            // Prefer H.264 qualities friendly to iPhone 4S (sd1/sd2/ld first, then hd/origin)
                            NSArray *order = [NSArray arrayWithObjects:@"sd1", @"sd2", @"ld", @"hd", @"origin", nil];
                            for (NSString *qk in order) {
                                NSDictionary *qv = [qdata objectForKey:qk];
                                if (![qv isKindOfClass:[NSDictionary class]]) continue;
                                NSDictionary *ms = [qv objectForKey:@"main"];
                                NSDictionary *bs = [qv objectForKey:@"backup"];
                                NSString *flv = [ms isKindOfClass:[NSDictionary class]] ? TC6SafeStr([ms objectForKey:@"flv"], @"") : @"";
                                if (flv.length == 0 && [bs isKindOfClass:[NSDictionary class]]) flv = TC6SafeStr([bs objectForKey:@"flv"], @"");
                                NSString *hls = [ms isKindOfClass:[NSDictionary class]] ? TC6SafeStr([ms objectForKey:@"hls"], @"") : @"";
                                if (hls.length == 0 && [bs isKindOfClass:[NSDictionary class]]) hls = TC6SafeStr([bs objectForKey:@"hls"], @"");
                                if (flv.length > 0 || hls.length > 0) {
                                    room.flvURL = flv;
                                    room.hlsURL = hls;
                                    room.qualityLabel = [qk uppercaseString];
                                    break;
                                }
                            }
                        }
                    }
                    if (!room.isLive) {
                        err = @"Creator n\u00e0y \u0111\u00e3 k\u1ebft th\u00fac ph\u00e1t tr\u1ef1c ti\u1ebfp.";
                    } else if (room.flvURL.length == 0 && room.hlsURL.length == 0) {
                        err = @"Kh\u00f4ng l\u1ea5y \u0111\u01b0\u1ee3c lu\u1ed3ng ph\u00e1t LIVE.";
                    }
                } else {
                    err = @"Kh\u00f4ng t\u00ecm th\u1ea5y ph\u00f2ng LIVE.";
                }
            }
        } else {
            err = resp.errorMessage ? resp.errorMessage : @"Kh\u00f4ng k\u1ebft n\u1ed1i \u0111\u01b0\u1ee3c m\u00e1y ch\u1ee7 LIVE.";
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            TC6TikTokAPI *strongSelf = weakSelf;
            if (strongSelf && room) {
                [strongSelf.liveStatusCache setObject:[NSNumber numberWithBool:room.isLive] forKey:[clean lowercaseString]];
            }
            if (completion) completion(room, err);
        });
    });
}

static id TC6ExtractScriptJSON(NSString *html, NSString *marker) {
    if (html.length == 0 || marker.length == 0) return nil;
    NSRange rStart = [html rangeOfString:marker];
    if (rStart.location == NSNotFound) return nil;
    NSRange rGt = [html rangeOfString:@">" options:0 range:NSMakeRange(rStart.location, html.length - rStart.location)];
    if (rGt.location == NSNotFound) return nil;
    NSUInteger jStart = rGt.location + 1;
    NSRange rEnd = [html rangeOfString:@"</script>" options:0 range:NSMakeRange(jStart, html.length - jStart)];
    if (rEnd.location == NSNotFound) return nil;
    NSString *jsonStr = [html substringWithRange:NSMakeRange(jStart, rEnd.location - jStart)];
    NSData *jd = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
    if (!jd) return nil;
    return [NSJSONSerialization JSONObjectWithData:jd options:0 error:nil];
}

- (void)fetchUserProfile:(NSString *)uniqueId
              completion:(void (^)(TC6UserResult *user, NSArray *videos, NSString *errorMsg))completion {
    NSString *clean = [uniqueId stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([clean hasPrefix:@"@"]) clean = [clean substringFromIndex:1];
    if (clean.length == 0) {
        if (completion) completion(nil, [NSArray array], @"Empty username");
        return;
    }

    NSString *sid = [[TC6Config sharedConfig] sessionId];
    __weak TC6TikTokAPI *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        TC6UserResult *res = [[TC6UserResult alloc] init];
        res.uniqueId = clean;
        res.nickname = clean;
        BOOL gotProfile = NO;
        NSMutableArray *clips = [NSMutableArray array];
        NSString *errMsg = nil;

        // 1. Direct tiktok.com/@user -> bio, full stats, videoCount, and LIVE roomId!
        NSString *profileURL = [NSString stringWithFormat:@"https://www.tiktok.com/@%@", TC6PercentEncode(clean)];
        NSMutableDictionary *hdr = [NSMutableDictionary dictionary];
        if (sid.length > 8) [hdr setObject:[NSString stringWithFormat:@"sessionid=%@", sid] forKey:@"Cookie"];
        TC6HTTPResponse *r1 = TC6NetRequestSync(profileURL, @"GET", hdr, nil, 3);
        if (r1.statusCode == 200 && r1.body.length > 200) {
            NSString *html = [[NSString alloc] initWithData:r1.body encoding:NSUTF8StringEncoding];
            id obj = TC6ExtractScriptJSON(html, @"id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\"");
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSDictionary *scope = [(NSDictionary *)obj objectForKey:@"__DEFAULT_SCOPE__"];
                NSDictionary *ud = [scope isKindOfClass:[NSDictionary class]] ? [scope objectForKey:@"webapp.user-detail"] : nil;
                NSDictionary *ui = [ud isKindOfClass:[NSDictionary class]] ? [ud objectForKey:@"userInfo"] : nil;
                NSDictionary *u = [ui isKindOfClass:[NSDictionary class]] ? [ui objectForKey:@"user"] : nil;
                NSDictionary *st = [ui isKindOfClass:[NSDictionary class]] ? [ui objectForKey:@"stats"] : nil;
                if ([u isKindOfClass:[NSDictionary class]]) {
                    gotProfile = YES;
                    res.uniqueId = TC6SafeStr([u objectForKey:@"uniqueId"], clean);
                    res.nickname = TC6SafeStr([u objectForKey:@"nickname"], res.uniqueId);
                    res.avatarURL = TC6SafeStr([u objectForKey:@"avatarMedium"], TC6SafeStr([u objectForKey:@"avatarThumb"], @""));
                    res.signature = TC6SafeStr([u objectForKey:@"signature"], @"");
                    res.roomId = TC6SafeStr([u objectForKey:@"roomId"], @"");
                    res.verified = (TC6SafeInt([u objectForKey:@"verified"]) != 0);
                    if ([st isKindOfClass:[NSDictionary class]]) {
                        res.followingCount = TC6SafeDouble([st objectForKey:@"followingCount"]);
                        res.followerCount = TC6SafeDouble([st objectForKey:@"followerCount"]);
                        res.heartCount = TC6SafeDouble([st objectForKey:@"heart"]);
                        if (res.heartCount < 0.5) res.heartCount = TC6SafeDouble([st objectForKey:@"heartCount"]);
                        res.videoCount = TC6SafeInt([st objectForKey:@"videoCount"]);
                    }
                }
            }
        } else {
            errMsg = r1.errorMessage;
        }

        // 2. Direct tiktok.com/embed/@user -> real latest creator video clips!
        NSString *embedURL = [NSString stringWithFormat:@"https://www.tiktok.com/embed/@%@", TC6PercentEncode(clean)];
        TC6HTTPResponse *r2 = TC6NetRequestSync(embedURL, @"GET", nil, nil, 3);
        if (r2.statusCode == 200 && r2.body.length > 500) {
            NSString *html2 = [[NSString alloc] initWithData:r2.body encoding:NSUTF8StringEncoding];
            id obj2 = TC6ExtractScriptJSON(html2, @"id=\"__FRONTITY_CONNECT_STATE__\"");
            if ([obj2 isKindOfClass:[NSDictionary class]]) {
                NSDictionary *src = [(NSDictionary *)obj2 objectForKey:@"source"];
                NSDictionary *sdata = [src isKindOfClass:[NSDictionary class]] ? [src objectForKey:@"data"] : nil;
                if ([sdata isKindOfClass:[NSDictionary class]]) {
                    for (NSString *k in sdata) {
                        NSDictionary *entry = [sdata objectForKey:k];
                        if (![entry isKindOfClass:[NSDictionary class]]) continue;
                        NSDictionary *ui2 = [entry objectForKey:@"userInfo"];
                        if ([ui2 isKindOfClass:[NSDictionary class]] && !gotProfile) {
                            gotProfile = YES;
                            res.uniqueId = TC6SafeStr([ui2 objectForKey:@"uniqueId"], clean);
                            res.nickname = TC6SafeStr([ui2 objectForKey:@"nickname"], res.uniqueId);
                            res.avatarURL = TC6SafeStr([ui2 objectForKey:@"avatarThumbUrl"], @"");
                            res.signature = TC6SafeStr([ui2 objectForKey:@"signature"], @"");
                            res.followingCount = TC6SafeDouble([ui2 objectForKey:@"followingCount"]);
                            res.followerCount = TC6SafeDouble([ui2 objectForKey:@"followerCount"]);
                            res.heartCount = TC6SafeDouble([ui2 objectForKey:@"heartCount"]);
                            res.verified = (TC6SafeInt([ui2 objectForKey:@"verified"]) != 0);
                        }
                        NSArray *vlist = [entry objectForKey:@"videoList"];
                        if ([vlist isKindOfClass:[NSArray class]]) {
                            for (id vObj in vlist) {
                                if (![vObj isKindOfClass:[NSDictionary class]]) continue;
                                NSDictionary *vd = (NSDictionary *)vObj;
                                NSString *vid = TC6SafeStr([vd objectForKey:@"id"], @"");
                                if (vid.length == 0) continue;
                                TC6Video *cv = [[TC6Video alloc] init];
                                cv.videoId = vid;
                                cv.title = TC6SafeStr([vd objectForKey:@"desc"], @"");
                                cv.coverURL = TC6SafeStr([vd objectForKey:@"coverUrl"], TC6SafeStr([vd objectForKey:@"originCoverUrl"], @""));
                                cv.playCount = TC6SafeDouble([vd objectForKey:@"playCount"]);
                                cv.authorUniqueId = TC6SafeStr([vd objectForKey:@"authorUniqueId"], res.uniqueId);
                                cv.authorNickname = res.nickname;
                                cv.authorAvatarURL = res.avatarURL;
                                cv.authorIsLive = [res isLive];
                                [clips addObject:cv];
                            }
                        }
                    }
                }
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            TC6TikTokAPI *strongSelf = weakSelf;
            if (strongSelf && gotProfile) {
                [strongSelf.liveStatusCache setObject:[NSNumber numberWithBool:[res isLive]] forKey:[clean lowercaseString]];
            }
            if (gotProfile || clips.count > 0) {
                if (completion) completion(res, clips, nil);
            } else {
                if (completion) completion(nil, [NSArray array], errMsg ? errMsg : @"Kh\u00f4ng t\u1ea3i \u0111\u01b0\u1ee3c trang c\u00e1 nh\u00e2n");
            }
        });
    });
}

- (void)checkCreatorLiveStatus:(NSString *)uniqueId
                    completion:(void (^)(BOOL isLive))completion {
    NSString *clean = [[uniqueId stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([clean hasPrefix:@"@"]) clean = [clean substringFromIndex:1];
    if (clean.length == 0) {
        if (completion) completion(NO);
        return;
    }
    NSNumber *cached = [self.liveStatusCache objectForKey:clean];
    if (cached) {
        if (completion) completion([cached boolValue]);
        return;
    }

    __weak TC6TikTokAPI *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        BOOL live = NO;
        NSString *profileURL = [NSString stringWithFormat:@"https://www.tiktok.com/@%@", TC6PercentEncode(clean)];
        TC6HTTPResponse *r = TC6NetRequestSync(profileURL, @"GET", nil, nil, 2);
        if (r.statusCode == 200 && r.body.length > 200) {
            NSString *html = [[NSString alloc] initWithData:r.body encoding:NSUTF8StringEncoding];
            id obj = TC6ExtractScriptJSON(html, @"id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\"");
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSDictionary *scope = [(NSDictionary *)obj objectForKey:@"__DEFAULT_SCOPE__"];
                NSDictionary *ud = [scope isKindOfClass:[NSDictionary class]] ? [scope objectForKey:@"webapp.user-detail"] : nil;
                NSDictionary *ui = [ud isKindOfClass:[NSDictionary class]] ? [ud objectForKey:@"userInfo"] : nil;
                NSDictionary *u = [ui isKindOfClass:[NSDictionary class]] ? [ui objectForKey:@"user"] : nil;
                if ([u isKindOfClass:[NSDictionary class]]) {
                    NSString *rid = TC6SafeStr([u objectForKey:@"roomId"], @"");
                    live = (rid.length > 0 && ![rid isEqualToString:@"0"]);
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            TC6TikTokAPI *strongSelf = weakSelf;
            if (strongSelf) {
                [strongSelf.liveStatusCache setObject:[NSNumber numberWithBool:live] forKey:clean];
            }
            if (completion) completion(live);
        });
    });
}

- (void)resolveVideoById:(NSString *)videoId
          authorUniqueId:(NSString *)authorUniqueId
              completion:(void (^)(TC6Video *video, NSString *errorMsg))completion {
    if (videoId.length == 0) {
        if (completion) completion(nil, @"Empty video ID");
        return;
    }
    NSString *au = (authorUniqueId.length > 0) ? authorUniqueId : @"tiktok";
    NSString *target = [NSString stringWithFormat:@"https://www.tiktok.com/@%@/video/%@", au, videoId];
    NSString *url = [NSString stringWithFormat:@"https://www.tikwm.com/api/?url=%@", TC6PercentEncode(target)];

    [self performPacedTikWMGET:url completion:^(TC6HTTPResponse *resp) {
        if (resp.statusCode == 200 && resp.body.length > 20) {
            id json = [NSJSONSerialization JSONObjectWithData:resp.body options:0 error:nil];
            if ([json isKindOfClass:[NSDictionary class]]) {
                id d = [(NSDictionary *)json objectForKey:@"data"];
                if ([d isKindOfClass:[NSDictionary class]]) {
                    NSArray *list = TC6ParseTikWMVideos([NSArray arrayWithObject:d]);
                    if (list.count > 0) {
                        if (completion) completion([list objectAtIndex:0], nil);
                        return;
                    }
                }
            }
        }
        NSString *err = resp.errorMessage.length > 0 ? resp.errorMessage : @"Kh\u00f4ng m\u1edf \u0111\u01b0\u1ee3c video n\u00e0y";
        if (completion) completion(nil, err);
    }];
}

- (void)requestQRCodeWithCompletion:(void (^)(UIImage *qrImage, NSString *token, NSString *errorMsg))completion {
    NSString *url = @"https://www.tiktok.com/passport/web/get_qrcode/?aid=1459&language=en&next=https%3A%2F%2Fwww.tiktok.com%2F";
    NSDictionary *hdr = [NSDictionary dictionaryWithObjectsAndKeys:
        @"https://www.tiktok.com/", @"Referer",
        @"application/json", @"Accept",
        nil];
    TC6NetRequestAsync(url, @"GET", hdr, nil, ^(TC6HTTPResponse *resp) {
        if (resp.statusCode == 200 && resp.body.length > 50) {
            id obj = [NSJSONSerialization JSONObjectWithData:resp.body options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSDictionary *data = [(NSDictionary *)obj objectForKey:@"data"];
                if ([data isKindOfClass:[NSDictionary class]]) {
                    NSString *qrB64 = TC6SafeStr([data objectForKey:@"qrcode"], @"");
                    NSString *token = TC6SafeStr([data objectForKey:@"token"], @"");
                    NSData *pngData = TC6Base64Decode(qrB64);
                    UIImage *img = pngData ? [UIImage imageWithData:pngData] : nil;
                    if (img && token.length > 0) {
                        if (completion) completion(img, token, nil);
                        return;
                    }
                }
            }
        }
        NSString *err = resp.errorMessage.length > 0 ? resp.errorMessage
            : [NSString stringWithFormat:@"QR error (HTTP %ld)", (long)resp.statusCode];
        if (completion) completion(nil, nil, err);
    });
}

- (void)pollQRToken:(NSString *)token
         completion:(void (^)(NSString *status, NSString *sessionId, NSString *errorMsg))completion {
    if (token.length == 0) {
        if (completion) completion(@"expired", nil, nil);
        return;
    }
    NSString *url = [NSString stringWithFormat:@"https://www.tiktok.com/passport/web/check_qrconnect/?aid=1459&token=%@&next=https%%3A%%2F%%2Fwww.tiktok.com%%2F",
                     TC6PercentEncode(token)];
    NSDictionary *hdr = [NSDictionary dictionaryWithObjectsAndKeys:
        @"https://www.tiktok.com/", @"Referer",
        @"application/json", @"Accept",
        nil];
    TC6NetRequestAsync(url, @"GET", hdr, nil, ^(TC6HTTPResponse *resp) {
        if (resp.statusCode == 200 && resp.body.length > 20) {
            id obj = [NSJSONSerialization JSONObjectWithData:resp.body options:0 error:nil];
            if ([obj isKindOfClass:[NSDictionary class]]) {
                NSDictionary *data = [(NSDictionary *)obj objectForKey:@"data"];
                if ([data isKindOfClass:[NSDictionary class]]) {
                    NSString *st = TC6SafeStr([data objectForKey:@"status"], @"new");
                    NSString *sid = TC6ExtractCookieValue(resp.setCookies, @"sessionid");
                    if (!sid) sid = TC6ExtractCookieValue(resp.setCookies, @"sid_tt");
                    if (completion) completion(st, sid, nil);
                    return;
                }
            }
        }
        if (completion) completion(@"error", nil, resp.errorMessage);
    });
}

- (void)runPipelineTestWithCompletion:(void (^)(NSString *report))completion {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSMutableString *rep = [NSMutableString string];

        // 1. Direct mbedTLS TLS 1.2/GCM to TikTok QR API
        TC6HTTPResponse *r1 = TC6NetRequestSync(
            @"https://www.tiktok.com/passport/web/get_qrcode/?aid=1459&language=en&next=https%3A%2F%2Fwww.tiktok.com%2F",
            @"GET", nil, nil, 2);
        [rep appendFormat:@"1. mbedTLS -> tiktok.com QR: %@ (HTTP %ld)\n",
            (r1.statusCode == 200 ? @"OK" : @"FAIL"), (long)r1.statusCode];

        // 2. Feed JSON
        NSString *reg = [TC6Config sharedConfig].regionCode;
        TC6HTTPResponse *r2 = TC6NetRequestSync(
            [NSString stringWithFormat:@"https://www.tikwm.com/api/feed/list?region=%@&count=2", reg],
            @"GET", nil, nil, 2);
        NSArray *vids = nil;
        if (r2.statusCode == 200 && r2.body.length > 20) {
            id j = [NSJSONSerialization JSONObjectWithData:r2.body options:0 error:nil];
            if ([j isKindOfClass:[NSDictionary class]]) {
                vids = TC6ParseTikWMVideos([(NSDictionary *)j objectForKey:@"data"]);
            }
        }
        [rep appendFormat:@"2. Feed (%@): %@ (%lu videos)\n",
            reg, (vids.count > 0 ? @"OK" : @"FAIL"), (unsigned long)vids.count];

        // 3. WebP Decode & 4. Direct Local MP4 Cache test
        BOOL webpOK = NO;
        BOOL mp4OK = NO;
        NSUInteger mp4Bytes = 0;
        NSInteger mp4Ms = 0;
        NSString *mp4Err = nil;
        if (vids.count > 0) {
            TC6Video *first = [vids objectAtIndex:0];
            if (first.authorAvatarURL.length > 0) {
                TC6HTTPResponse *r3 = TC6NetRequestSync(first.authorAvatarURL, @"GET", nil, nil, 3);
                UIImage *av = TC6DecodeImageData(r3.body);
                webpOK = (av != nil && av.size.width > 10.0f);
            }
            if (first.playURL.length > 0) {
                mp4OK = [[TC6VideoCache sharedCache] downloadSyncForTestURL:first.playURL
                                                                   bytesOut:&mp4Bytes
                                                                      msOut:&mp4Ms
                                                                     errOut:&mp4Err];
            }
        }
        [rep appendFormat:@"3. libwebp Avatar Decode: %@\n", webpOK ? @"OK" : @"SKIP/FAIL"];
        if (mp4OK) {
            [rep appendFormat:@"4. MP4 Cache (1 TLS): OK (%lu KB in %ld ms)",
                (unsigned long)(mp4Bytes / 1024), (long)mp4Ms];
        } else {
            [rep appendFormat:@"4. MP4 Cache (1 TLS): FAIL (%@)", mp4Err ? mp4Err : @"error"];
        }

        NSString *lastCrash = [[NSUserDefaults standardUserDefaults] stringForKey:@"TC6LastCrashLog"];
        if (lastCrash.length > 0) {
            [rep appendFormat:@"\n\nLast crash:\n%@", lastCrash];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(rep);
        });
    });
}

@end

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
        self.muted = [ud boolForKey:@"TC6Muted"];
    }
    return self;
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

@interface TC6TikTokAPI ()
@property (nonatomic, strong) NSMutableArray *seenOrder;
@property (nonatomic, strong) NSMutableSet *seenVideoIds;
@property (nonatomic, assign) CFAbsoluteTime lastTikWMTime;
@property (nonatomic, assign) NSUInteger regionRotateCursor;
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

- (void)fetchFeedForTab:(NSInteger)tabIndex
                 region:(NSString *)region
             isLoadMore:(BOOL)isLoadMore
             completion:(void (^)(NSArray *videos, NSString *errorMsg))completion {
    [self fetchFeedAttempt:0 tabIndex:tabIndex region:region isLoadMore:isLoadMore completion:completion];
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

- (void)fetchUserProfile:(NSString *)uniqueId
              completion:(void (^)(TC6UserResult *user, NSArray *videos, NSString *errorMsg))completion {
    NSString *clean = [uniqueId stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([clean hasPrefix:@"@"]) clean = [clean substringFromIndex:1];
    if (clean.length == 0) {
        if (completion) completion(nil, [NSArray array], @"Empty username");
        return;
    }

    NSString *url = [NSString stringWithFormat:@"https://www.tiktok.com/@%@", TC6PercentEncode(clean)];
    NSMutableDictionary *hdr = [NSMutableDictionary dictionary];
    NSString *sid = [[TC6Config sharedConfig] sessionId];
    if (sid.length > 8) {
        [hdr setObject:[NSString stringWithFormat:@"sessionid=%@", sid] forKey:@"Cookie"];
    }

    TC6NetRequestAsync(url, @"GET", hdr, nil, ^(TC6HTTPResponse *resp) {
        if (resp.statusCode == 200 && resp.body.length > 200) {
            NSString *html = [[NSString alloc] initWithData:resp.body encoding:NSUTF8StringEncoding];
            NSString *marker = @"id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\"";
            NSRange rStart = [html rangeOfString:marker];
            if (rStart.location != NSNotFound) {
                NSRange rGt = [html rangeOfString:@">" options:0 range:NSMakeRange(rStart.location, html.length - rStart.location)];
                if (rGt.location != NSNotFound) {
                    NSUInteger jStart = rGt.location + 1;
                    NSRange rEnd = [html rangeOfString:@"</script>" options:0 range:NSMakeRange(jStart, html.length - jStart)];
                    if (rEnd.location != NSNotFound) {
                        NSString *jsonStr = [html substringWithRange:NSMakeRange(jStart, rEnd.location - jStart)];
                        NSData *jd = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
                        id obj = [NSJSONSerialization JSONObjectWithData:jd options:0 error:nil];
                        if ([obj isKindOfClass:[NSDictionary class]]) {
                            NSDictionary *scope = [(NSDictionary *)obj objectForKey:@"__DEFAULT_SCOPE__"];
                            NSDictionary *ud = [scope isKindOfClass:[NSDictionary class]] ? [scope objectForKey:@"webapp.user-detail"] : nil;
                            NSDictionary *ui = [ud isKindOfClass:[NSDictionary class]] ? [ud objectForKey:@"userInfo"] : nil;
                            NSDictionary *u = [ui isKindOfClass:[NSDictionary class]] ? [ui objectForKey:@"user"] : nil;
                            NSDictionary *st = [ui isKindOfClass:[NSDictionary class]] ? [ui objectForKey:@"stats"] : nil;
                            if ([u isKindOfClass:[NSDictionary class]]) {
                                TC6UserResult *res = [[TC6UserResult alloc] init];
                                res.uniqueId = TC6SafeStr([u objectForKey:@"uniqueId"], clean);
                                res.nickname = TC6SafeStr([u objectForKey:@"nickname"], res.uniqueId);
                                res.avatarURL = TC6SafeStr([u objectForKey:@"avatarMedium"], TC6SafeStr([u objectForKey:@"avatarThumb"], @""));
                                if ([st isKindOfClass:[NSDictionary class]]) {
                                    res.followerCount = TC6SafeDouble([st objectForKey:@"followerCount"]);
                                    res.heartCount = TC6SafeDouble([st objectForKey:@"heart"]);
                                    res.videoCount = TC6SafeInt([st objectForKey:@"videoCount"]);
                                }
                                if (completion) completion(res, [NSArray array], nil);
                                return;
                            }
                        }
                    }
                }
            }
        }
        if (completion) completion(nil, [NSArray array], resp.errorMessage ? resp.errorMessage : @"Kh\u00f4ng t\u1ea3i \u0111\u01b0\u1ee3c h\u1ed3 s\u01a1");
    });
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

#import "TC6FeedViewController.h"
#import "TC6Net.h"
#import "TC6UIStyle.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <QuartzCore/QuartzCore.h>

static const NSUInteger kTC6LongVideoThresholdBytes = 10 * 1024 * 1024; // > 10 MB uses instant-cancel stream proxy

// ============================================================================
// Native AVPlayerLayer View
// ============================================================================
@interface TC6PlayerSurface : UIView
- (AVPlayerLayer *)playerLayer;
@end

@implementation TC6PlayerSurface
+ (Class)layerClass { return [AVPlayerLayer class]; }
- (AVPlayerLayer *)playerLayer { return (AVPlayerLayer *)self.layer; }
@end

// ============================================================================
// Single Full-Bleed Classic iOS 6 Video / Photo-Slideshow Page
// ============================================================================
@interface TC6VideoPageView : UIView <UIScrollViewDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) TC6Video *video;
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UIView *videoHostView;
@property (nonatomic, strong) UIScrollView *photoScroll;
@property (nonatomic, strong) NSMutableArray *photoImageViews;
@property (nonatomic, strong) UILabel *photoBadgeLabel;
@property (nonatomic, strong) CAGradientLayer *bottomShade;
@property (nonatomic, strong) UIImageView *avatarView;
@property (nonatomic, strong) UIView *avatarLiveRing;
@property (nonatomic, strong) UILabel *liveBadgeLabel;
@property (nonatomic, strong) UILabel *usernameLabel;
@property (nonatomic, strong) UIButton *creatorTapBtn;
@property (nonatomic, strong) UILabel *captionLabel;
@property (nonatomic, strong) UILabel *musicLabel;

@property (nonatomic, strong) UIButton *muteBtn;
@property (nonatomic, strong) UIButton *likeBtn;
@property (nonatomic, strong) UILabel *likeCountLabel;
@property (nonatomic, strong) UIButton *commentBtn;
@property (nonatomic, strong) UILabel *commentCountLabel;
@property (nonatomic, strong) UIButton *shareBtn;
@property (nonatomic, strong) UILabel *shareCountLabel;

@property (nonatomic, strong) UIView *progressTrack;
@property (nonatomic, strong) UIView *progressFill;
@property (nonatomic, strong) UIImageView *pausedGlyph;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *loadStatusLabel;
@property (nonatomic, copy) NSString *boundCoverURL;
@property (nonatomic, copy) NSString *boundAvatarURL;
@property (nonatomic, assign) BOOL mediaBound;

@property (nonatomic, strong) UIView *scrubTouchArea;
@property (nonatomic, strong) UIPanGestureRecognizer *scrubPanGR;
@property (nonatomic, strong) UIView *progressThumb;
@property (nonatomic, strong) UILabel *scrubTimeLabel;
@property (nonatomic, assign) CGFloat currentProgress;
@property (nonatomic, assign) CGFloat scrubStartFraction;
@property (nonatomic, assign) BOOL scrubbing;
@property (nonatomic, copy) void (^onScrubChanged)(CGFloat fraction, BOOL dragging, BOOL finished);

- (void)configureMetadataWithVideo:(TC6Video *)video muted:(BOOL)muted;
- (void)bindMedia;
- (void)unbindMedia;
- (void)advancePhotoSlideIfPossible;
- (void)updateLikeState:(BOOL)liked;
- (void)updateMuteState:(BOOL)muted;
- (void)updateLiveBadge:(BOOL)isLive;
- (void)applyFitMode:(BOOL)fillMode;
- (void)setProgressFraction:(CGFloat)frac;
- (void)setScrubTimeText:(NSString *)text;
- (void)setLoadingStatusText:(NSString *)text;
@end

@implementation TC6VideoPageView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor blackColor];
        self.clipsToBounds = YES;
        self.photoImageViews = [NSMutableArray array];

        self.coverView = [[UIImageView alloc] initWithFrame:self.bounds];
        self.coverView.contentMode = [TC6Config sharedConfig].videoFillMode ? UIViewContentModeScaleAspectFill : UIViewContentModeScaleAspectFit;
        self.coverView.clipsToBounds = YES;
        self.coverView.backgroundColor = [UIColor blackColor];
        [self addSubview:self.coverView];

        self.videoHostView = [[UIView alloc] initWithFrame:self.bounds];
        self.videoHostView.backgroundColor = [UIColor clearColor];
        self.videoHostView.userInteractionEnabled = NO;
        [self addSubview:self.videoHostView];

        // Horizontal Photo Slideshow viewer (shown only for TikTok Photo Mode posts!)
        self.photoScroll = [[UIScrollView alloc] initWithFrame:self.bounds];
        self.photoScroll.pagingEnabled = YES;
        self.photoScroll.showsHorizontalScrollIndicator = NO;
        self.photoScroll.showsVerticalScrollIndicator = NO;
        self.photoScroll.backgroundColor = [UIColor blackColor];
        self.photoScroll.delegate = self;
        self.photoScroll.hidden = YES;
        [self addSubview:self.photoScroll];

        self.bottomShade = [CAGradientLayer layer];
        self.bottomShade.colors = [NSArray arrayWithObjects:
            (id)[UIColor colorWithWhite:0.0f alpha:0.0f].CGColor,
            (id)[UIColor colorWithWhite:0.0f alpha:0.42f].CGColor,
            (id)[UIColor colorWithWhite:0.0f alpha:0.78f].CGColor,
            nil];
        self.bottomShade.locations = [NSArray arrayWithObjects:
            [NSNumber numberWithFloat:0.0f],
            [NSNumber numberWithFloat:0.50f],
            [NSNumber numberWithFloat:1.0f],
            nil];
        [self.layer addSublayer:self.bottomShade];

        self.photoBadgeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.photoBadgeLabel.font = [UIFont boldSystemFontOfSize:11.5f];
        self.photoBadgeLabel.textColor = [UIColor whiteColor];
        self.photoBadgeLabel.textAlignment = NSTextAlignmentCenter;
        self.photoBadgeLabel.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.58f];
        self.photoBadgeLabel.layer.cornerRadius = 11.0f;
        self.photoBadgeLabel.clipsToBounds = YES;
        self.photoBadgeLabel.hidden = YES;
        self.photoBadgeLabel.userInteractionEnabled = NO;
        [self addSubview:self.photoBadgeLabel];

        // Bottom-left creator avatar + LIVE red ring + @username + caption + music
        self.avatarLiveRing = [[UIView alloc] initWithFrame:CGRectZero];
        self.avatarLiveRing.backgroundColor = [UIColor clearColor];
        self.avatarLiveRing.layer.cornerRadius = 24.0f;
        self.avatarLiveRing.layer.borderWidth = 2.5f;
        self.avatarLiveRing.layer.borderColor = [UIColor colorWithRed:0.996f green:0.173f blue:0.333f alpha:1.0f].CGColor;
        self.avatarLiveRing.hidden = YES;
        self.avatarLiveRing.userInteractionEnabled = NO;
        [self addSubview:self.avatarLiveRing];

        self.avatarView = [[UIImageView alloc] initWithFrame:CGRectZero];
        self.avatarView.contentMode = UIViewContentModeScaleAspectFill;
        self.avatarView.clipsToBounds = YES;
        self.avatarView.layer.cornerRadius = 21.0f;
        self.avatarView.layer.borderWidth = 1.5f;
        self.avatarView.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.85f].CGColor;
        [self addSubview:self.avatarView];

        self.liveBadgeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.liveBadgeLabel.text = @"LIVE";
        self.liveBadgeLabel.font = [UIFont boldSystemFontOfSize:8.5f];
        self.liveBadgeLabel.textColor = [UIColor whiteColor];
        self.liveBadgeLabel.textAlignment = NSTextAlignmentCenter;
        self.liveBadgeLabel.backgroundColor = [UIColor colorWithRed:0.996f green:0.173f blue:0.333f alpha:1.0f];
        self.liveBadgeLabel.layer.cornerRadius = 4.0f;
        self.liveBadgeLabel.clipsToBounds = YES;
        self.liveBadgeLabel.hidden = YES;
        self.liveBadgeLabel.userInteractionEnabled = NO;
        [self addSubview:self.liveBadgeLabel];

        self.usernameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.usernameLabel.font = [UIFont boldSystemFontOfSize:15.5f];
        self.usernameLabel.textColor = [UIColor whiteColor];
        self.usernameLabel.backgroundColor = [UIColor clearColor];
        self.usernameLabel.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.75f];
        self.usernameLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        [self addSubview:self.usernameLabel];

        self.creatorTapBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        self.creatorTapBtn.backgroundColor = [UIColor clearColor];
        [self addSubview:self.creatorTapBtn];

        self.captionLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.captionLabel.font = [UIFont systemFontOfSize:13.0f];
        self.captionLabel.textColor = [UIColor colorWithWhite:0.96f alpha:1.0f];
        self.captionLabel.numberOfLines = 2;
        self.captionLabel.backgroundColor = [UIColor clearColor];
        self.captionLabel.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.75f];
        self.captionLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        [self addSubview:self.captionLabel];

        self.musicLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.musicLabel.font = [UIFont systemFontOfSize:12.0f];
        self.musicLabel.textColor = [UIColor colorWithWhite:0.92f alpha:1.0f];
        self.musicLabel.backgroundColor = [UIColor clearColor];
        self.musicLabel.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.75f];
        self.musicLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        [self addSubview:self.musicLabel];

        // Right-side classic iOS 6 glossy dark circles
        UIImage *circleBg = TC6GlossyCircleButtonImage(42.0f);
        self.muteBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.muteBtn setBackgroundImage:circleBg forState:UIControlStateNormal];
        [self addSubview:self.muteBtn];

        self.likeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.likeBtn setBackgroundImage:circleBg forState:UIControlStateNormal];
        [self addSubview:self.likeBtn];

        self.likeCountLabel = [self makeCountLabel];
        [self addSubview:self.likeCountLabel];

        self.commentBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.commentBtn setBackgroundImage:circleBg forState:UIControlStateNormal];
        [self.commentBtn setImage:TC6DrawGlyph(TC6GlyphComment, 20.0f, [UIColor whiteColor]) forState:UIControlStateNormal];
        [self addSubview:self.commentBtn];

        self.commentCountLabel = [self makeCountLabel];
        [self addSubview:self.commentCountLabel];

        self.shareBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.shareBtn setBackgroundImage:circleBg forState:UIControlStateNormal];
        [self.shareBtn setImage:TC6DrawGlyph(TC6GlyphShare, 19.0f, [UIColor whiteColor]) forState:UIControlStateNormal];
        [self addSubview:self.shareBtn];

        self.shareCountLabel = [self makeCountLabel];
        [self addSubview:self.shareCountLabel];

        // Bottom interactive crimson progress bar + scrub thumb + live time pill
        self.progressTrack = [[UIView alloc] initWithFrame:CGRectZero];
        self.progressTrack.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.24f];
        self.progressTrack.userInteractionEnabled = NO;
        [self addSubview:self.progressTrack];

        self.progressFill = [[UIView alloc] initWithFrame:CGRectZero];
        self.progressFill.backgroundColor = [UIColor colorWithRed:0.98f green:0.14f blue:0.32f alpha:1.0f];
        [self.progressTrack addSubview:self.progressFill];

        self.progressThumb = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 12.0f, 12.0f)];
        self.progressThumb.backgroundColor = [UIColor whiteColor];
        self.progressThumb.layer.cornerRadius = 6.0f;
        self.progressThumb.layer.borderWidth = 1.0f;
        self.progressThumb.layer.borderColor = [UIColor colorWithRed:0.98f green:0.14f blue:0.32f alpha:0.95f].CGColor;
        self.progressThumb.hidden = YES;
        self.progressThumb.userInteractionEnabled = NO;
        [self addSubview:self.progressThumb];

        self.scrubTimeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.scrubTimeLabel.font = [UIFont boldSystemFontOfSize:12.5f];
        self.scrubTimeLabel.textColor = [UIColor whiteColor];
        self.scrubTimeLabel.textAlignment = NSTextAlignmentCenter;
        self.scrubTimeLabel.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.74f];
        self.scrubTimeLabel.layer.cornerRadius = 11.0f;
        self.scrubTimeLabel.clipsToBounds = YES;
        self.scrubTimeLabel.hidden = YES;
        self.scrubTimeLabel.userInteractionEnabled = NO;
        [self addSubview:self.scrubTimeLabel];

        self.scrubTouchArea = [[UIView alloc] initWithFrame:CGRectZero];
        self.scrubTouchArea.backgroundColor = [UIColor clearColor];
        self.scrubTouchArea.userInteractionEnabled = YES;
        self.scrubPanGR = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onScrubPan:)];
        self.scrubPanGR.maximumNumberOfTouches = 1;
        self.scrubPanGR.delegate = self;
        [self.scrubTouchArea addGestureRecognizer:self.scrubPanGR];
        [self addSubview:self.scrubTouchArea];

        self.pausedGlyph = [[UIImageView alloc] initWithImage:TC6DrawGlyph(TC6GlyphPlay, 54.0f, [UIColor colorWithWhite:1.0f alpha:0.86f])];
        self.pausedGlyph.hidden = YES;
        self.pausedGlyph.userInteractionEnabled = NO;
        [self addSubview:self.pausedGlyph];

        self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
        self.spinner.hidesWhenStopped = YES;
        [self addSubview:self.spinner];

        self.loadStatusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        self.loadStatusLabel.font = [UIFont boldSystemFontOfSize:11.5f];
        self.loadStatusLabel.textColor = [UIColor whiteColor];
        self.loadStatusLabel.textAlignment = NSTextAlignmentCenter;
        self.loadStatusLabel.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.55f];
        self.loadStatusLabel.layer.cornerRadius = 10.0f;
        self.loadStatusLabel.clipsToBounds = YES;
        self.loadStatusLabel.hidden = YES;
        self.loadStatusLabel.userInteractionEnabled = NO;
        [self addSubview:self.loadStatusLabel];
    }
    return self;
}

- (UILabel *)makeCountLabel {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.font = [UIFont boldSystemFontOfSize:11.5f];
    l.textColor = [UIColor whiteColor];
    l.textAlignment = NSTextAlignmentCenter;
    l.backgroundColor = [UIColor clearColor];
    l.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.85f];
    l.shadowOffset = CGSizeMake(0.0f, 1.0f);
    return l;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.coverView.frame = self.bounds;
    self.videoHostView.frame = self.bounds;
    self.photoScroll.frame = self.bounds;
    for (NSUInteger i = 0; i < self.photoImageViews.count; i++) {
        UIImageView *iv = [self.photoImageViews objectAtIndex:i];
        iv.frame = CGRectMake((CGFloat)i * w, 0.0f, w, h);
    }
    self.photoScroll.contentSize = CGSizeMake(w * MAX((NSUInteger)1, self.photoImageViews.count), h);
    self.photoBadgeLabel.frame = CGRectMake(w - 72.0f, 12.0f, 60.0f, 22.0f);
    self.bottomShade.frame = CGRectMake(0.0f, h - 185.0f, w, 185.0f);

    // Right column (42pt glossy circles stacked neatly)
    CGFloat rx = w - 52.0f;
    CGFloat bottomY = h - 12.0f;
    self.shareCountLabel.frame = CGRectMake(rx - 6.0f, bottomY - 16.0f, 54.0f, 15.0f);
    self.shareBtn.frame = CGRectMake(rx, bottomY - 16.0f - 44.0f, 42.0f, 42.0f);

    CGFloat cBot = CGRectGetMinY(self.shareBtn.frame) - 8.0f;
    self.commentCountLabel.frame = CGRectMake(rx - 6.0f, cBot - 15.0f, 54.0f, 15.0f);
    self.commentBtn.frame = CGRectMake(rx, cBot - 15.0f - 44.0f, 42.0f, 42.0f);

    CGFloat lBot = CGRectGetMinY(self.commentBtn.frame) - 8.0f;
    self.likeCountLabel.frame = CGRectMake(rx - 6.0f, lBot - 15.0f, 54.0f, 15.0f);
    self.likeBtn.frame = CGRectMake(rx, lBot - 15.0f - 44.0f, 42.0f, 42.0f);

    self.muteBtn.frame = CGRectMake(rx, CGRectGetMinY(self.likeBtn.frame) - 52.0f, 42.0f, 42.0f);

    // Bottom-left info column
    CGFloat lx = 12.0f;
    CGFloat lw = rx - lx - 12.0f;
    self.musicLabel.frame = CGRectMake(lx, h - 25.0f, lw, 16.0f);
    self.captionLabel.frame = CGRectMake(lx, h - 62.0f, lw, 35.0f);
    self.avatarView.frame = CGRectMake(lx, h - 110.0f, 42.0f, 42.0f);
    self.avatarLiveRing.frame = CGRectMake(lx - 3.0f, h - 113.0f, 48.0f, 48.0f);
    self.liveBadgeLabel.frame = CGRectMake(lx + 7.0f, h - 75.0f, 28.0f, 12.0f);
    self.usernameLabel.frame = CGRectMake(lx + 50.0f, h - 100.0f, MAX(60.0f, lw - 50.0f), 22.0f);
    self.creatorTapBtn.frame = CGRectMake(lx - 4.0f, h - 114.0f, lw + 4.0f, 50.0f);

    CGFloat barH = self.scrubbing ? 6.0f : 3.0f;
    self.progressTrack.frame = CGRectMake(0.0f, h - barH, w, barH);
    self.progressFill.frame = CGRectMake(0.0f, 0.0f, w * self.currentProgress, barH);
    self.progressThumb.center = CGPointMake(MAX(6.0f, MIN(w - 6.0f, w * self.currentProgress)), h - barH * 0.5f);
    self.scrubTimeLabel.frame = CGRectMake((w - 116.0f) * 0.5f, h - 42.0f, 116.0f, 22.0f);
    self.scrubTouchArea.frame = CGRectMake(0.0f, h - 26.0f, w, 26.0f);
    self.pausedGlyph.center = CGPointMake(w * 0.5f, h * 0.5f);
    self.spinner.center = CGPointMake(w * 0.5f, h * 0.48f);
    self.loadStatusLabel.frame = CGRectMake((w - 156.0f) * 0.5f, h * 0.48f + 26.0f, 156.0f, 22.0f);
}

- (void)configureMetadataWithVideo:(TC6Video *)video muted:(BOOL)muted {
    self.video = video;
    self.mediaBound = NO;
    self.coverView.image = nil;
    self.avatarView.image = TC6FallbackAvatarImage(video.authorUniqueId, 42.0f);

    for (UIView *iv in self.photoImageViews) [iv removeFromSuperview];
    [self.photoImageViews removeAllObjects];

    BOOL isPhoto = [video isPhotoSlideshow];
    self.photoScroll.hidden = !isPhoto;
    self.photoBadgeLabel.hidden = !isPhoto;
    if (isPhoto) {
        NSArray *urls = (video.imageURLs.count > 0)
            ? video.imageURLs
            : (video.coverURL.length > 0 ? [NSArray arrayWithObject:video.coverURL] : [NSArray array]);
        CGFloat w = MAX(320.0f, self.bounds.size.width);
        CGFloat h = MAX(380.0f, self.bounds.size.height);
        for (NSUInteger i = 0; i < urls.count; i++) {
            UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake((CGFloat)i * w, 0.0f, w, h)];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.backgroundColor = [UIColor blackColor];
            iv.clipsToBounds = YES;
            [self.photoScroll addSubview:iv];
            [self.photoImageViews addObject:iv];
        }
        self.photoScroll.contentSize = CGSizeMake(w * MAX((NSUInteger)1, self.photoImageViews.count), h);
        [self.photoScroll setContentOffset:CGPointZero animated:NO];
        self.photoBadgeLabel.text = [NSString stringWithFormat:@"1 / %lu", (unsigned long)MAX((NSUInteger)1, urls.count)];
    }

    self.usernameLabel.text = [NSString stringWithFormat:@"@%@", video.authorUniqueId.length > 0 ? video.authorUniqueId : @"tiktok"];
    self.captionLabel.text = video.title.length > 0 ? video.title : @"#fyp";
    NSString *musicLine = (video.musicTitle.length > 0)
        ? [NSString stringWithFormat:@"\u266b %@", video.musicTitle]
        : @"\u266b original sound";
    self.musicLabel.text = musicLine;

    self.likeCountLabel.text = TC6FormatCount(video.likeCount);
    self.commentCountLabel.text = TC6FormatCount(video.commentCount);
    self.shareCountLabel.text = TC6FormatCount(video.shareCount);

    BOOL liked = [[TC6Store sharedStore] isVideoFavorited:video.videoId];
    [self updateLikeState:liked];
    [self updateMuteState:muted];
    [self updateLiveBadge:video.authorIsLive];
    [self applyFitMode:[TC6Config sharedConfig].videoFillMode];
    [self setProgressFraction:0.0f];
    [self setLoadingStatusText:nil];
}

- (void)bindMedia {
    if (self.mediaBound || !self.video) return;
    self.mediaBound = YES;

    if ([self.video isPhotoSlideshow]) {
        NSArray *urls = (self.video.imageURLs.count > 0)
            ? self.video.imageURLs
            : (self.video.coverURL.length > 0 ? [NSArray arrayWithObject:self.video.coverURL] : [NSArray array]);
        for (NSUInteger i = 0; i < urls.count && i < self.photoImageViews.count; i++) {
            NSString *u = [urls objectAtIndex:i];
            UIImageView *iv = [self.photoImageViews objectAtIndex:i];
            UIImage *cached = [[TC6ImageCache sharedCache] cachedImageForURL:u];
            if (cached) {
                iv.image = cached;
            } else if (u.length > 0) {
                __weak TC6VideoPageView *weakSelf = self;
                [[TC6ImageCache sharedCache] loadImageForURL:u completion:^(UIImage *img) {
                    if (weakSelf && weakSelf.mediaBound && img && i < weakSelf.photoImageViews.count) {
                        ((UIImageView *)[weakSelf.photoImageViews objectAtIndex:i]).image = img;
                    }
                }];
            }
        }
    } else {
        self.boundCoverURL = self.video.coverURL;
        UIImage *cov = [[TC6ImageCache sharedCache] cachedImageForURL:self.video.coverURL];
        if (cov) {
            self.coverView.image = cov;
        } else if (self.video.coverURL.length > 0) {
            NSString *exp = [self.video.coverURL copy];
            __weak TC6VideoPageView *weakSelf = self;
            [[TC6ImageCache sharedCache] loadImageForURL:exp completion:^(UIImage *img) {
                if (weakSelf && weakSelf.mediaBound && [weakSelf.boundCoverURL isEqualToString:exp] && img) {
                    weakSelf.coverView.image = img;
                }
            }];
        }
    }

    self.boundAvatarURL = self.video.authorAvatarURL;
    UIImage *av = [[TC6ImageCache sharedCache] cachedImageForURL:self.video.authorAvatarURL];
    if (av) {
        self.avatarView.image = av;
    } else if (self.video.authorAvatarURL.length > 0) {
        NSString *expA = [self.video.authorAvatarURL copy];
        __weak TC6VideoPageView *weakSelf = self;
        [[TC6ImageCache sharedCache] loadImageForURL:expA completion:^(UIImage *img) {
            if (weakSelf && weakSelf.mediaBound && [weakSelf.boundAvatarURL isEqualToString:expA] && img) {
                weakSelf.avatarView.image = img;
            }
        }];
    }
}

- (void)unbindMedia {
    if (!self.mediaBound) return;
    self.mediaBound = NO;
    self.coverView.image = nil;
    for (UIImageView *iv in self.photoImageViews) iv.image = nil;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView == self.photoScroll && self.photoImageViews.count > 1) {
        CGFloat w = MAX(1.0f, scrollView.bounds.size.width);
        NSInteger page = (NSInteger)lroundf(scrollView.contentOffset.x / w);
        if (page < 0) page = 0;
        if (page >= (NSInteger)self.photoImageViews.count) page = (NSInteger)self.photoImageViews.count - 1;
        self.photoBadgeLabel.text = [NSString stringWithFormat:@"%ld / %lu", (long)(page + 1), (unsigned long)self.photoImageViews.count];
    }
}

- (void)advancePhotoSlideIfPossible {
    if (self.photoScroll.hidden || self.photoImageViews.count <= 1) return;
    if (self.photoScroll.isDragging || self.photoScroll.isDecelerating) return;
    CGFloat w = MAX(1.0f, self.photoScroll.bounds.size.width);
    NSInteger cur = (NSInteger)lroundf(self.photoScroll.contentOffset.x / w);
    NSInteger next = (cur + 1) % (NSInteger)self.photoImageViews.count;
    [self.photoScroll setContentOffset:CGPointMake((CGFloat)next * w, 0.0f) animated:YES];
}

- (void)updateLikeState:(BOOL)liked {
    UIColor *col = liked ? [UIColor colorWithRed:1.0f green:0.18f blue:0.34f alpha:1.0f] : [UIColor whiteColor];
    [self.likeBtn setImage:TC6DrawGlyph(TC6GlyphHeart, 21.0f, col) forState:UIControlStateNormal];
}

- (void)updateMuteState:(BOOL)muted {
    [self.muteBtn setImage:TC6DrawGlyph(muted ? TC6GlyphSoundOff : TC6GlyphSoundOn, 20.0f, [UIColor whiteColor])
                  forState:UIControlStateNormal];
}

- (void)updateLiveBadge:(BOOL)isLive {
    self.avatarLiveRing.hidden = !isLive;
    self.liveBadgeLabel.hidden = !isLive;
    self.avatarView.layer.borderColor = isLive
        ? [UIColor blackColor].CGColor
        : [UIColor colorWithWhite:1.0f alpha:0.85f].CGColor;
}

- (void)applyFitMode:(BOOL)fillMode {
    self.coverView.contentMode = fillMode ? UIViewContentModeScaleAspectFill : UIViewContentModeScaleAspectFit;
}

- (void)setProgressFraction:(CGFloat)frac {
    CGFloat f = MAX(0.0f, MIN(1.0f, frac));
    self.currentProgress = f;
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat barH = self.scrubbing ? 6.0f : 3.0f;
    self.progressTrack.frame = CGRectMake(0.0f, h - barH, w, barH);
    self.progressFill.frame = CGRectMake(0.0f, 0.0f, w * f, barH);
    self.progressThumb.center = CGPointMake(MAX(6.0f, MIN(w - 6.0f, w * f)), h - barH * 0.5f);
}

- (void)setScrubTimeText:(NSString *)text {
    if (text.length > 0) {
        self.scrubTimeLabel.text = text;
        self.scrubTimeLabel.hidden = NO;
    } else {
        self.scrubTimeLabel.hidden = YES;
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.scrubPanGR) {
        CGPoint vel = [self.scrubPanGR velocityInView:self];
        return (fabsf((float)vel.x) >= fabsf((float)vel.y));
    }
    return YES;
}

- (void)onScrubPan:(UIPanGestureRecognizer *)pan {
    CGFloat w = MAX(1.0f, self.bounds.size.width);
    CGPoint tr = [pan translationInView:self];

    if (pan.state == UIGestureRecognizerStateBegan) {
        self.scrubbing = YES;
        self.scrubStartFraction = self.currentProgress;
        self.progressThumb.hidden = NO;
        CGFloat frac = MAX(0.0f, MIN(1.0f, self.scrubStartFraction + (tr.x / w)));
        [self setProgressFraction:frac];
        if (self.onScrubChanged) self.onScrubChanged(frac, YES, NO);
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat frac = MAX(0.0f, MIN(1.0f, self.scrubStartFraction + (tr.x / w)));
        [self setProgressFraction:frac];
        if (self.onScrubChanged) self.onScrubChanged(frac, YES, NO);
    } else if (pan.state == UIGestureRecognizerStateEnded ||
               pan.state == UIGestureRecognizerStateCancelled ||
               pan.state == UIGestureRecognizerStateFailed) {
        CGFloat frac = MAX(0.0f, MIN(1.0f, self.scrubStartFraction + (tr.x / w)));
        self.scrubbing = NO;
        self.progressThumb.hidden = YES;
        self.scrubTimeLabel.hidden = YES;
        [self setProgressFraction:frac];
        if (self.onScrubChanged) self.onScrubChanged(frac, NO, YES);
    }
}

- (void)setLoadingStatusText:(NSString *)text {
    if (text.length > 0) {
        self.loadStatusLabel.text = text;
        self.loadStatusLabel.hidden = NO;
    } else {
        self.loadStatusLabel.hidden = YES;
    }
}

@end

// ============================================================================
// Modern TikTok Dark Bottom-Sheet Comments Overlay (Video Keeps Playing Above!)
// ============================================================================
static NSString *TC6FormatRelativeTime(double ts) {
    if (ts < 1000000.0) return @"";
    double now = [[NSDate date] timeIntervalSince1970];
    double diff = now - ts;
    if (diff < 60.0) return @"v\u1eeba xong";
    if (diff < 3600.0) return [NSString stringWithFormat:@"%ld ph\u00fat", (long)(diff / 60.0)];
    if (diff < 86400.0) return [NSString stringWithFormat:@"%ld gi\u1edd", (long)(diff / 3600.0)];
    if (diff < 86400.0 * 30.0) return [NSString stringWithFormat:@"%ld ng\u00e0y", (long)(diff / 86400.0)];
    return [NSString stringWithFormat:@"%ld th\u00e1ng", (long)(diff / (86400.0 * 30.0))];
}

@interface TC6CommentsSheetView : UIView <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) TC6Video *video;
@property (nonatomic, copy) void (^onRequestClose)(void);
@property (nonatomic, strong) UIButton *topBackdropBtn;
@property (nonatomic, strong) UIView *sheetPanel;
@property (nonatomic, strong) UIImageView *headerBar;
@property (nonatomic, strong) UILabel *headerTitleLbl;
@property (nonatomic, strong) UIButton *closeBtn;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *emptyLbl;
@property (nonatomic, strong) NSMutableArray *comments;
@property (nonatomic, assign) NSInteger nextCursor;
@property (nonatomic, assign) BOOL hasMore;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) BOOL closed;
@property (nonatomic, assign) BOOL reloadPending;
@property (nonatomic, assign) CGFloat topVideoAreaHeight;
- (id)initWithFrame:(CGRect)frame video:(TC6Video *)video topVideoHeight:(CGFloat)topH;
- (void)prepareForClose;
@end

@implementation TC6CommentsSheetView

- (void)dealloc {
    self.closed = YES;
    self.tableView.dataSource = nil;
    self.tableView.delegate = nil;
}

- (void)prepareForClose {
    self.closed = YES;
    self.onRequestClose = nil;
    self.tableView.dataSource = nil;
    self.tableView.delegate = nil;
}

- (void)scheduleTableReload {
    if (self.closed || self.reloadPending) return;
    self.reloadPending = YES;
    __weak TC6CommentsSheetView *weakSelf = self;
    dispatch_time_t when = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(140LL * NSEC_PER_MSEC));
    dispatch_after(when, dispatch_get_main_queue(), ^{
        TC6CommentsSheetView *strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.reloadPending = NO;
        if (!strongSelf.closed && strongSelf.tableView.dataSource == strongSelf) {
            [strongSelf.tableView reloadData];
        }
    });
}

- (id)initWithFrame:(CGRect)frame video:(TC6Video *)video topVideoHeight:(CGFloat)topH {
    self = [super initWithFrame:frame];
    if (self) {
        self.video = video;
        self.topVideoAreaHeight = topH;
        self.comments = [NSMutableArray array];
        self.backgroundColor = [UIColor clearColor];

        // Transparent tap zone over the live playing video above the sheet -> dismisses sheet!
        self.topBackdropBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        self.topBackdropBtn.backgroundColor = [UIColor clearColor];
        [self.topBackdropBtn addTarget:self action:@selector(onCloseTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.topBackdropBtn];

        // Classic iOS 6 skeuomorphic bottom sheet (glossy slate-blue header + grooved white table!)
        self.sheetPanel = [[UIView alloc] initWithFrame:CGRectZero];
        self.sheetPanel.backgroundColor = [UIColor colorWithRed:0.96f green:0.97f blue:0.98f alpha:1.0f];
        self.sheetPanel.layer.cornerRadius = 8.0f;
        self.sheetPanel.layer.borderWidth = 1.0f;
        self.sheetPanel.layer.borderColor = [UIColor colorWithRed:0.20f green:0.26f blue:0.35f alpha:0.90f].CGColor;
        self.sheetPanel.clipsToBounds = YES;
        [self addSubview:self.sheetPanel];

        self.headerBar = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 40.0f)];
        self.headerBar.image = TC6GlossyBlueBarImage(40.0f);
        self.headerBar.userInteractionEnabled = YES;
        [self.sheetPanel addSubview:self.headerBar];

        self.headerTitleLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.headerTitleLbl.font = [UIFont boldSystemFontOfSize:16.5f];
        self.headerTitleLbl.textColor = [UIColor whiteColor];
        self.headerTitleLbl.textAlignment = NSTextAlignmentCenter;
        self.headerTitleLbl.backgroundColor = [UIColor clearColor];
        self.headerTitleLbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.55f];
        self.headerTitleLbl.shadowOffset = CGSizeMake(0.0f, -1.0f);
        self.headerTitleLbl.text = video.commentCount > 0.5
            ? [NSString stringWithFormat:@"%@ b\u00ecnh lu\u1eadn", TC6FormatCount(video.commentCount)]
            : @"B\u00ecnh lu\u1eadn";
        [self.headerBar addSubview:self.headerTitleLbl];

        self.closeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        self.closeBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12.0f];
        self.closeBtn.layer.cornerRadius = 5.0f;
        self.closeBtn.layer.borderWidth = 1.0f;
        self.closeBtn.layer.borderColor = [UIColor colorWithWhite:0.0f alpha:0.35f].CGColor;
        self.closeBtn.backgroundColor = [UIColor colorWithRed:0.29f green:0.41f blue:0.57f alpha:0.92f];
        [self.closeBtn setTitle:@"\u0110\u00f3ng" forState:UIControlStateNormal];
        [self.closeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [self.closeBtn addTarget:self action:@selector(onCloseTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.headerBar addSubview:self.closeBtn];

        self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
        self.tableView.backgroundColor = [UIColor colorWithRed:0.97f green:0.975f blue:0.985f alpha:1.0f];
        self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
        self.tableView.separatorColor = [UIColor colorWithRed:0.83f green:0.85f blue:0.89f alpha:1.0f];
        self.tableView.dataSource = self;
        self.tableView.delegate = self;
        [self.sheetPanel addSubview:self.tableView];

        self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        self.spinner.hidesWhenStopped = YES;
        [self.sheetPanel addSubview:self.spinner];

        self.emptyLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.emptyLbl.font = [UIFont systemFontOfSize:13.0f];
        self.emptyLbl.textColor = [UIColor colorWithWhite:0.42f alpha:1.0f];
        self.emptyLbl.textAlignment = NSTextAlignmentCenter;
        self.emptyLbl.numberOfLines = 2;
        self.emptyLbl.backgroundColor = [UIColor clearColor];
        self.emptyLbl.hidden = YES;
        [self.sheetPanel addSubview:self.emptyLbl];

        [self layoutSheetSubviews];
        [self loadCommentsPage:0];
    }
    return self;
}

- (void)layoutSheetSubviews {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat topH = self.topVideoAreaHeight;
    CGFloat sheetH = MAX(180.0f, h - topH) + 8.0f;

    self.topBackdropBtn.frame = CGRectMake(0.0f, 0.0f, w, topH);
    self.sheetPanel.frame = CGRectMake(0.0f, topH, w, sheetH);
    self.headerBar.frame = CGRectMake(0.0f, 0.0f, w, 40.0f);
    self.headerTitleLbl.frame = CGRectMake(66.0f, 0.0f, MAX(80.0f, w - 132.0f), 40.0f);
    self.closeBtn.frame = CGRectMake(w - 58.0f, 6.0f, 50.0f, 28.0f);
    CGFloat tblH = MAX(60.0f, h - topH - 40.0f);
    self.tableView.frame = CGRectMake(0.0f, 40.0f, w, tblH);
    self.spinner.center = CGPointMake(w * 0.5f, 40.0f + tblH * 0.42f);
    self.emptyLbl.frame = CGRectMake(24.0f, 40.0f + tblH * 0.36f, w - 48.0f, 44.0f);
}

- (void)onCloseTapped {
    if (self.onRequestClose) self.onRequestClose();
}

- (void)loadCommentsPage:(NSInteger)cursor {
    if (self.loading || !self.video) return;
    self.loading = YES;
    if (cursor == 0) {
        self.emptyLbl.hidden = YES;
        [self.spinner startAnimating];
    }
    __weak TC6CommentsSheetView *weakSelf = self;
    [[TC6TikTokAPI sharedAPI] fetchCommentsForVideoId:self.video.videoId cursor:cursor completion:^(NSArray *cmts, NSInteger nextCur, BOOL more, NSString *errMsg) {
        TC6CommentsSheetView *strongSelf = weakSelf;
        if (!strongSelf || strongSelf.closed) return;
        strongSelf.loading = NO;
        [strongSelf.spinner stopAnimating];
        if (cmts.count > 0) {
            [strongSelf.comments addObjectsFromArray:cmts];
            strongSelf.nextCursor = nextCur;
            strongSelf.hasMore = more;
            strongSelf.emptyLbl.hidden = YES;
            [strongSelf.tableView reloadData];
        } else if (strongSelf.comments.count == 0) {
            strongSelf.emptyLbl.text = errMsg.length > 0 ? errMsg : @"Ch\u01b0a c\u00f3 b\u00ecnh lu\u1eadn n\u00e0o.";
            strongSelf.emptyLbl.hidden = NO;
        } else {
            strongSelf.hasMore = NO;
            [strongSelf.tableView reloadData];
        }
    }];
}

- (void)expandRepliesForRow:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)self.comments.count) return;
    TC6Comment *parent = [self.comments objectAtIndex:(NSUInteger)row];
    if (parent.isReply || parent.repliesExpanded || parent.loadingReplies || parent.replyCount <= 0) return;

    parent.loadingReplies = YES;
    [self.tableView reloadData];

    __weak TC6CommentsSheetView *weakSelf = self;
    [[TC6TikTokAPI sharedAPI] fetchRepliesForVideoId:self.video.videoId commentId:parent.commentId completion:^(NSArray *replies, NSString *errMsg) {
        TC6CommentsSheetView *strongSelf = weakSelf;
        if (!strongSelf || strongSelf.closed) return;
        parent.loadingReplies = NO;
        parent.repliesExpanded = YES;
        NSUInteger idx = [strongSelf.comments indexOfObject:parent];
        if (idx != NSNotFound && replies.count > 0) {
            NSIndexSet *iset = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(idx + 1, replies.count)];
            [strongSelf.comments insertObjects:replies atIndexes:iset];
        }
        [strongSelf.tableView reloadData];
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.comments.count + (self.hasMore ? 1 : 0);
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row >= (NSInteger)self.comments.count) return 44.0f;
    TC6Comment *c = [self.comments objectAtIndex:(NSUInteger)indexPath.row];
    CGFloat leftX = c.isReply ? 82.0f : 50.0f;
    CGFloat textW = MAX(120.0f, tableView.bounds.size.width - leftX - 48.0f);
    CGSize sz = [c.text sizeWithFont:[UIFont systemFontOfSize:13.0f]
                   constrainedToSize:CGSizeMake(textW, 240.0f)
                       lineBreakMode:NSLineBreakByWordWrapping];
    CGFloat h = 24.0f + ceilf(sz.height) + 22.0f;
    if (!c.isReply && c.replyCount > 0 && !c.repliesExpanded) h += 20.0f;
    return MAX(54.0f, h);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row >= (NSInteger)self.comments.count) {
        static NSString *mid = @"TC6ClassicMoreCmt";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:mid];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:mid];
            cell.backgroundColor = [UIColor colorWithRed:0.95f green:0.96f blue:0.98f alpha:1.0f];
            cell.contentView.backgroundColor = [UIColor clearColor];
            cell.selectionStyle = UITableViewCellSelectionStyleBlue;
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
            cell.textLabel.font = [UIFont boldSystemFontOfSize:13.5f];
            cell.textLabel.textColor = [UIColor colorWithRed:0.22f green:0.35f blue:0.56f alpha:1.0f];
        }
        cell.textLabel.text = self.loading ? @"\u0110ang t\u1ea3i th\u00eam..." : @"T\u1ea3i th\u00eam b\u00ecnh lu\u1eadn...";
        return cell;
    }

    static NSString *cid = @"TC6ClassicCmtCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UIView *replyStripe = [[UIView alloc] initWithFrame:CGRectZero];
        replyStripe.tag = 100;
        replyStripe.backgroundColor = [UIColor colorWithRed:0.56f green:0.65f blue:0.78f alpha:1.0f];
        [cell.contentView addSubview:replyStripe];

        UIImageView *av = [[UIImageView alloc] initWithFrame:CGRectZero];
        av.tag = 101;
        av.contentMode = UIViewContentModeScaleAspectFill;
        av.clipsToBounds = YES;
        av.layer.borderWidth = 1.0f;
        av.layer.borderColor = [UIColor colorWithRed:0.76f green:0.79f blue:0.84f alpha:1.0f].CGColor;
        [cell.contentView addSubview:av];

        UILabel *nameL = [[UILabel alloc] initWithFrame:CGRectZero];
        nameL.tag = 102;
        nameL.font = [UIFont boldSystemFontOfSize:12.5f];
        nameL.textColor = [UIColor colorWithRed:0.15f green:0.21f blue:0.32f alpha:1.0f];
        nameL.backgroundColor = [UIColor clearColor];
        [cell.contentView addSubview:nameL];

        UILabel *bodyL = [[UILabel alloc] initWithFrame:CGRectZero];
        bodyL.tag = 103;
        bodyL.font = [UIFont systemFontOfSize:13.0f];
        bodyL.textColor = [UIColor colorWithWhite:0.12f alpha:1.0f];
        bodyL.numberOfLines = 0;
        bodyL.backgroundColor = [UIColor clearColor];
        [cell.contentView addSubview:bodyL];

        UILabel *metaL = [[UILabel alloc] initWithFrame:CGRectZero];
        metaL.tag = 104;
        metaL.font = [UIFont systemFontOfSize:11.0f];
        metaL.textColor = [UIColor colorWithRed:0.48f green:0.52f blue:0.58f alpha:1.0f];
        metaL.backgroundColor = [UIColor clearColor];
        [cell.contentView addSubview:metaL];

        UILabel *replyL = [[UILabel alloc] initWithFrame:CGRectZero];
        replyL.tag = 105;
        replyL.font = [UIFont boldSystemFontOfSize:11.5f];
        replyL.textColor = [UIColor colorWithRed:0.22f green:0.35f blue:0.56f alpha:1.0f];
        replyL.backgroundColor = [UIColor clearColor];
        [cell.contentView addSubview:replyL];

        UILabel *likeL = [[UILabel alloc] initWithFrame:CGRectZero];
        likeL.tag = 106;
        likeL.font = [UIFont boldSystemFontOfSize:11.0f];
        likeL.textColor = [UIColor colorWithRed:0.44f green:0.49f blue:0.56f alpha:1.0f];
        likeL.textAlignment = NSTextAlignmentCenter;
        likeL.numberOfLines = 2;
        likeL.backgroundColor = [UIColor clearColor];
        [cell.contentView addSubview:likeL];
    }

    TC6Comment *c = [self.comments objectAtIndex:(NSUInteger)indexPath.row];
    UIColor *rowBg = c.isReply
        ? [UIColor colorWithRed:0.93f green:0.945f blue:0.965f alpha:1.0f]
        : [UIColor whiteColor];
    cell.backgroundColor = rowBg;
    cell.contentView.backgroundColor = rowBg;

    CGFloat w = tableView.bounds.size.width;
    CGFloat avX = c.isReply ? 50.0f : 12.0f;
    CGFloat avSize = c.isReply ? 24.0f : 32.0f;
    CGFloat leftX = avX + avSize + 8.0f;
    CGFloat textW = MAX(120.0f, w - leftX - 46.0f);

    CGSize sz = [c.text sizeWithFont:[UIFont systemFontOfSize:13.0f]
                   constrainedToSize:CGSizeMake(textW, 240.0f)
                       lineBreakMode:NSLineBreakByWordWrapping];

    UIView *replyStripe = [cell.contentView viewWithTag:100];
    UIImageView *av = (UIImageView *)[cell.contentView viewWithTag:101];
    UILabel *nameL = (UILabel *)[cell.contentView viewWithTag:102];
    UILabel *bodyL = (UILabel *)[cell.contentView viewWithTag:103];
    UILabel *metaL = (UILabel *)[cell.contentView viewWithTag:104];
    UILabel *replyL = (UILabel *)[cell.contentView viewWithTag:105];
    UILabel *likeL = (UILabel *)[cell.contentView viewWithTag:106];

    CGFloat bodyH = ceilf(sz.height) + 2.0f;
    replyStripe.hidden = !c.isReply;
    if (c.isReply) {
        replyStripe.frame = CGRectMake(40.0f, 6.0f, 2.0f, MAX(34.0f, bodyH + 28.0f));
    }

    av.frame = CGRectMake(avX, 8.0f, avSize, avSize);
    av.layer.cornerRadius = avSize * 0.5f;
    UIImage *cachedAv = [[TC6ImageCache sharedCache] cachedImageForURL:c.authorAvatarURL];
    av.image = cachedAv ? cachedAv : TC6FallbackAvatarImage(c.authorName, avSize);
    if (!cachedAv && c.authorAvatarURL.length > 0) {
        NSString *uCopy = [c.authorAvatarURL copy];
        __weak TC6CommentsSheetView *weakSelf = self;
        [[TC6ImageCache sharedCache] loadImageForURL:uCopy completion:^(UIImage *img) {
            TC6CommentsSheetView *strongSelf = weakSelf;
            if (strongSelf && !strongSelf.closed && img) {
                [strongSelf scheduleTableReload];
            }
        }];
    }

    nameL.frame = CGRectMake(leftX, 6.0f, textW, 15.0f);
    nameL.text = c.authorName;

    bodyL.frame = CGRectMake(leftX, 22.0f, textW, bodyH);
    bodyL.text = c.text;

    NSString *rt = TC6FormatRelativeTime(c.createTime);
    metaL.frame = CGRectMake(leftX, 24.0f + bodyH, textW, 15.0f);
    metaL.text = rt.length > 0 ? [NSString stringWithFormat:@"%@   \u2022   Tr\u1ea3 l\u1eddi", rt] : @"Tr\u1ea3 l\u1eddi";

    if (!c.isReply && c.replyCount > 0 && !c.repliesExpanded) {
        replyL.hidden = NO;
        replyL.frame = CGRectMake(leftX, 42.0f + bodyH, textW, 16.0f);
        replyL.text = c.loadingReplies
            ? @"\u2014 \u0110ang t\u1ea3i c\u00e2u tr\u1ea3 l\u1eddi..."
            : [NSString stringWithFormat:@"\u2014 Xem %ld c\u00e2u tr\u1ea3 l\u1eddi \u25be", (long)c.replyCount];
    } else {
        replyL.hidden = YES;
    }

    likeL.frame = CGRectMake(w - 44.0f, 16.0f, 38.0f, 28.0f);
    likeL.text = [NSString stringWithFormat:@"\u2665\n%@", TC6FormatCount(c.likeCount)];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= (NSInteger)self.comments.count) {
        if (self.hasMore && !self.loading) [self loadCommentsPage:self.nextCursor];
        return;
    }
    [self expandRepliesForRow:indexPath.row];
}

@end

// ============================================================================
// TC6FeedViewController (Hybrid Short-Cache + Long-Stream + Photo Slideshow!)
// ============================================================================
static void *kTC6StatusCtx = &kTC6StatusCtx;

@interface TC6FeedViewController () <UIScrollViewDelegate>
@property (nonatomic, strong) UIImageView *topBarView;
@property (nonatomic, strong) UIButton *searchBtn;
@property (nonatomic, strong) UIButton *refreshBtn;
@property (nonatomic, strong) UIView *segWrap;
@property (nonatomic, strong) NSMutableArray *segButtons;
@property (nonatomic, assign) NSInteger selectedFeedTab;

@property (nonatomic, assign) BOOL modalClipMode;
@property (nonatomic, strong) NSArray *initialModalVideos;
@property (nonatomic, assign) NSInteger initialModalIndex;
@property (nonatomic, copy) NSString *modalHeaderTitle;
@property (nonatomic, copy) void (^onModalDismiss)(void);
@property (nonatomic, strong) UIButton *modalBackBtn;
@property (nonatomic, strong) UILabel *modalTitleLbl;
@property (nonatomic, assign) BOOL didInitialModalScroll;

@property (nonatomic, strong) UIScrollView *pagerScroll;
@property (nonatomic, strong) NSMutableArray *videos;
@property (nonatomic, strong) NSMutableArray *pageViews;
@property (nonatomic, assign) NSInteger currentPageIndex;
@property (nonatomic, assign) BOOL loadingMore;
@property (nonatomic, assign) BOOL screenActive;
@property (nonatomic, assign) NSUInteger playbackEpoch;
@property (nonatomic, assign) BOOL currentTriedFallback;
@property (nonatomic, assign) BOOL currentUsingStream;
@property (nonatomic, assign) BOOL currentStaticSingleFrame;
@property (nonatomic, assign) NSInteger consecutiveErrorCount;
@property (nonatomic, strong) NSTimer *photoSlideTimer;

@property (nonatomic, strong) TC6PlayerSurface *playerSurface;
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerItem *playerItem;
@property (nonatomic, strong) id timeObserver;
@property (nonatomic, assign) BOOL userPaused;

@property (nonatomic, strong) UIActivityIndicatorView *feedSpinner;
@property (nonatomic, strong) UILabel *feedErrorLabel;
@property (nonatomic, strong) UIView *loginGateView;
@property (nonatomic, strong) UIView *loginGateCard;
@property (nonatomic, strong) UILabel *loginGateTitle;
@property (nonatomic, strong) UILabel *loginGateDesc;
@property (nonatomic, strong) UIButton *loginGateBtn;
@property (nonatomic, strong) UILabel *toastLabel;
@property (nonatomic, strong) TC6CommentsSheetView *commentsSheet;
@property (nonatomic, assign) BOOL isScrubbingActive;
@end

@implementation TC6FeedViewController

- (id)initModalWithVideos:(NSArray *)videos
               startIndex:(NSInteger)startIndex
                    title:(NSString *)title
                onDismiss:(void (^)(void))onDismiss {
    self = [super init];
    if (self) {
        self.modalClipMode = YES;
        self.initialModalVideos = videos ? [videos copy] : [NSArray array];
        self.initialModalIndex = MAX(0, MIN(startIndex, (NSInteger)self.initialModalVideos.count - 1));
        self.modalHeaderTitle = title ? title : @"Video";
        self.onModalDismiss = onDismiss;
    }
    return self;
}

- (void)dealloc {
    [self.commentsSheet prepareForClose];
    self.pagerScroll.delegate = nil;
    [self.photoSlideTimer invalidate];
    self.photoSlideTimer = nil;
    [[TC6VideoCache sharedCache] cancelActiveAndPrefetch];
    [[TC6StreamProxy sharedProxy] cancelActiveStreams];
    [self teardownPlayer];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.videos = [NSMutableArray array];
    self.pageViews = [NSMutableArray array];
    self.selectedFeedTab = 2;
    self.currentPageIndex = -1;
    self.screenActive = YES;

    [self buildTopBar];
    [self buildPager];
    if (self.modalClipMode) {
        if (self.initialModalVideos.count > 0) {
            [self appendVideos:self.initialModalVideos];
        }
    } else {
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onAccountStatusChanged)
                                                     name:TC6AccountDidChangeNotification object:nil];
        [self reloadFeedForCurrentSettings];
    }
}

- (void)onAccountStatusChanged {
    if (!self.modalClipMode && (self.selectedFeedTab == 0 || self.selectedFeedTab == 1)) {
        [self reloadFeedForCurrentSettings];
    }
}

- (void)buildTopBar {
    self.topBarView = [[UIImageView alloc] initWithImage:TC6GlossyBlackBarImage(44.0f)];
    self.topBarView.userInteractionEnabled = YES;
    [self.view addSubview:self.topBarView];

    if (self.modalClipMode) {
        UIImage *bkNorm = TC6GlossyDarkButtonImage(CGSizeMake(68.0f, 30.0f), NO);
        UIImage *bkHi = TC6GlossyDarkButtonImage(CGSizeMake(68.0f, 30.0f), YES);
        self.modalBackBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.modalBackBtn setBackgroundImage:bkNorm forState:UIControlStateNormal];
        [self.modalBackBtn setBackgroundImage:bkHi forState:UIControlStateHighlighted];
        self.modalBackBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12.5f];
        [self.modalBackBtn setTitle:@"\u2039 Back" forState:UIControlStateNormal];
        [self.modalBackBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [self.modalBackBtn addTarget:self action:@selector(onModalBackTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.topBarView addSubview:self.modalBackBtn];

        self.modalTitleLbl = [[UILabel alloc] initWithFrame:CGRectZero];
        self.modalTitleLbl.font = [UIFont boldSystemFontOfSize:16.5f];
        self.modalTitleLbl.textColor = [UIColor whiteColor];
        self.modalTitleLbl.textAlignment = NSTextAlignmentCenter;
        self.modalTitleLbl.backgroundColor = [UIColor clearColor];
        self.modalTitleLbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.65f];
        self.modalTitleLbl.shadowOffset = CGSizeMake(0.0f, -1.0f);
        self.modalTitleLbl.text = self.modalHeaderTitle;
        [self.topBarView addSubview:self.modalTitleLbl];
        return;
    }

    UIImage *btnNorm = TC6GlossyDarkButtonImage(CGSizeMake(38.0f, 30.0f), NO);
    UIImage *btnHi = TC6GlossyDarkButtonImage(CGSizeMake(38.0f, 30.0f), YES);

    self.searchBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.searchBtn setBackgroundImage:btnNorm forState:UIControlStateNormal];
    [self.searchBtn setBackgroundImage:btnHi forState:UIControlStateHighlighted];
    [self.searchBtn setImage:TC6DrawGlyph(TC6GlyphSearch, 18.0f, [UIColor whiteColor]) forState:UIControlStateNormal];
    [self.searchBtn addTarget:self action:@selector(onSearchTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.topBarView addSubview:self.searchBtn];

    self.refreshBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.refreshBtn setBackgroundImage:btnNorm forState:UIControlStateNormal];
    [self.refreshBtn setBackgroundImage:btnHi forState:UIControlStateHighlighted];
    [self.refreshBtn setImage:TC6DrawGlyph(TC6GlyphRefresh, 17.0f, [UIColor whiteColor]) forState:UIControlStateNormal];
    [self.refreshBtn addTarget:self action:@selector(reloadFeedForCurrentSettings) forControlEvents:UIControlEventTouchUpInside];
    [self.topBarView addSubview:self.refreshBtn];

    self.segWrap = [[UIView alloc] initWithFrame:CGRectZero];
    self.segWrap.backgroundColor = [UIColor colorWithWhite:0.08f alpha:1.0f];
    self.segWrap.layer.cornerRadius = 6.0f;
    self.segWrap.layer.borderWidth = 1.0f;
    self.segWrap.layer.borderColor = [UIColor colorWithWhite:1.0f alpha:0.20f].CGColor;
    self.segWrap.clipsToBounds = YES;
    [self.topBarView addSubview:self.segWrap];

    NSArray *segTitles = [NSArray arrayWithObjects:@"Following", @"Friends", @"For You", nil];
    self.segButtons = [NSMutableArray array];
    for (NSUInteger i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = (NSInteger)i;
        b.titleLabel.font = [UIFont boldSystemFontOfSize:12.0f];
        [b setTitle:[segTitles objectAtIndex:i] forState:UIControlStateNormal];
        [b addTarget:self action:@selector(onSegmentTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.segWrap addSubview:b];
        [self.segButtons addObject:b];
    }
    [self updateSegmentStyles];
}

- (void)updateSegmentStyles {
    for (UIButton *b in self.segButtons) {
        BOOL sel = (b.tag == self.selectedFeedTab);
        b.backgroundColor = sel ? [UIColor colorWithWhite:0.32f alpha:0.95f] : [UIColor clearColor];
        [b setTitleColor:(sel ? [UIColor whiteColor] : [UIColor colorWithWhite:0.62f alpha:1.0f])
                forState:UIControlStateNormal];
    }
}

- (void)buildPager {
    self.pagerScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.pagerScroll.pagingEnabled = YES;
    self.pagerScroll.showsVerticalScrollIndicator = NO;
    self.pagerScroll.showsHorizontalScrollIndicator = NO;
    self.pagerScroll.delegate = self;
    self.pagerScroll.backgroundColor = [UIColor blackColor];
    [self.view addSubview:self.pagerScroll];

    self.playerSurface = [[TC6PlayerSurface alloc] initWithFrame:CGRectZero];
    self.playerSurface.backgroundColor = [UIColor clearColor];
    self.playerSurface.userInteractionEnabled = NO;
    self.playerSurface.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.playerSurface playerLayer].videoGravity = [TC6Config sharedConfig].videoFillMode
        ? AVLayerVideoGravityResizeAspectFill
        : AVLayerVideoGravityResizeAspect;

    self.feedSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.feedSpinner.hidesWhenStopped = YES;
    [self.view addSubview:self.feedSpinner];

    self.feedErrorLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.feedErrorLabel.font = [UIFont systemFontOfSize:13.0f];
    self.feedErrorLabel.textColor = [UIColor colorWithWhite:0.85f alpha:1.0f];
    self.feedErrorLabel.textAlignment = NSTextAlignmentCenter;
    self.feedErrorLabel.numberOfLines = 3;
    self.feedErrorLabel.backgroundColor = [UIColor clearColor];
    self.feedErrorLabel.hidden = YES;
    [self.view addSubview:self.feedErrorLabel];

    self.loginGateView = [[UIView alloc] initWithFrame:CGRectZero];
    self.loginGateView.backgroundColor = [UIColor colorWithWhite:0.06f alpha:1.0f];
    self.loginGateView.hidden = YES;
    [self.view addSubview:self.loginGateView];

    self.loginGateCard = [[UIView alloc] initWithFrame:CGRectZero];
    self.loginGateCard.backgroundColor = [UIColor colorWithRed:0.95f green:0.96f blue:0.98f alpha:1.0f];
    self.loginGateCard.layer.cornerRadius = 10.0f;
    self.loginGateCard.layer.borderWidth = 1.0f;
    self.loginGateCard.layer.borderColor = [UIColor colorWithWhite:0.65f alpha:1.0f].CGColor;
    [self.loginGateView addSubview:self.loginGateCard];

    self.loginGateTitle = [[UILabel alloc] initWithFrame:CGRectZero];
    self.loginGateTitle.font = [UIFont boldSystemFontOfSize:16.5f];
    self.loginGateTitle.textColor = [UIColor colorWithRed:0.14f green:0.20f blue:0.30f alpha:1.0f];
    self.loginGateTitle.textAlignment = NSTextAlignmentCenter;
    self.loginGateTitle.backgroundColor = [UIColor clearColor];
    [self.loginGateCard addSubview:self.loginGateTitle];

    self.loginGateDesc = [[UILabel alloc] initWithFrame:CGRectZero];
    self.loginGateDesc.font = [UIFont systemFontOfSize:13.0f];
    self.loginGateDesc.textColor = [UIColor colorWithWhite:0.34f alpha:1.0f];
    self.loginGateDesc.textAlignment = NSTextAlignmentCenter;
    self.loginGateDesc.numberOfLines = 3;
    self.loginGateDesc.backgroundColor = [UIColor clearColor];
    [self.loginGateCard addSubview:self.loginGateDesc];

    self.loginGateBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.loginGateBtn setBackgroundImage:TC6GlossyBlueBarImage(36.0f) forState:UIControlStateNormal];
    self.loginGateBtn.titleLabel.font = [UIFont boldSystemFontOfSize:14.0f];
    [self.loginGateBtn setTitle:@"\u0110\u0103ng nh\u1eadp b\u1eb1ng m\u00e3 QR" forState:UIControlStateNormal];
    [self.loginGateBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.loginGateBtn.layer.cornerRadius = 7.0f;
    self.loginGateBtn.layer.borderWidth = 1.0f;
    self.loginGateBtn.layer.borderColor = [UIColor colorWithRed:0.20f green:0.30f blue:0.46f alpha:1.0f].CGColor;
    self.loginGateBtn.clipsToBounds = YES;
    [self.loginGateBtn addTarget:self action:@selector(onLoginGateSignInTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.loginGateCard addSubview:self.loginGateBtn];

    self.toastLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.toastLabel.font = [UIFont boldSystemFontOfSize:12.0f];
    self.toastLabel.textColor = [UIColor whiteColor];
    self.toastLabel.textAlignment = NSTextAlignmentCenter;
    self.toastLabel.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.78f];
    self.toastLabel.layer.cornerRadius = 14.0f;
    self.toastLabel.clipsToBounds = YES;
    self.toastLabel.alpha = 0.0f;
    self.toastLabel.userInteractionEnabled = NO;
    [self.view addSubview:self.toastLabel];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    if (w < 100.0f || h < 100.0f) return;

    self.topBarView.frame = CGRectMake(0.0f, 0.0f, w, 44.0f);
    if (self.modalClipMode) {
        self.modalBackBtn.frame = CGRectMake(8.0f, 7.0f, 68.0f, 30.0f);
        self.modalTitleLbl.frame = CGRectMake(82.0f, 0.0f, MAX(80.0f, w - 164.0f), 44.0f);
    } else {
        self.searchBtn.frame = CGRectMake(6.0f, 7.0f, 38.0f, 30.0f);
        self.refreshBtn.frame = CGRectMake(w - 44.0f, 7.0f, 38.0f, 30.0f);

        CGFloat segX = 52.0f;
        CGFloat segW = MAX(120.0f, w - 104.0f);
        self.segWrap.frame = CGRectMake(segX, 7.0f, segW, 30.0f);
        CGFloat sw = floorf(segW / 3.0f);
        for (NSUInteger i = 0; i < self.segButtons.count; i++) {
            UIButton *b = [self.segButtons objectAtIndex:i];
            CGFloat bw = (i == 2) ? (segW - sw * 2.0f) : sw;
            b.frame = CGRectMake((CGFloat)i * sw, 0.0f, bw, 30.0f);
        }
    }

    CGFloat feedH = MAX(100.0f, h - 44.0f);
    if (!self.commentsSheet) {
        self.pagerScroll.frame = CGRectMake(0.0f, 44.0f, w, feedH);
    }
    for (NSUInteger i = 0; i < self.pageViews.count; i++) {
        TC6VideoPageView *pv = [self.pageViews objectAtIndex:i];
        pv.frame = CGRectMake(0.0f, (CGFloat)i * feedH, w, feedH);
    }
    self.pagerScroll.contentSize = CGSizeMake(w, MAX(feedH, (CGFloat)self.pageViews.count * feedH));
    if (self.modalClipMode && !self.didInitialModalScroll && self.pageViews.count > 0) {
        self.didInitialModalScroll = YES;
        NSInteger startIdx = MAX(0, MIN(self.initialModalIndex, (NSInteger)self.pageViews.count - 1));
        [self.pagerScroll setContentOffset:CGPointMake(0.0f, (CGFloat)startIdx * feedH) animated:NO];
        [self activatePageAtIndex:startIdx];
    } else if (!self.commentsSheet && self.currentPageIndex >= 0 && self.currentPageIndex < (NSInteger)self.pageViews.count) {
        TC6VideoPageView *cur = [self.pageViews objectAtIndex:(NSUInteger)self.currentPageIndex];
        self.playerSurface.frame = cur.videoHostView.bounds;
    }

    self.feedSpinner.center = CGPointMake(w * 0.5f, 44.0f + feedH * 0.5f);
    self.feedErrorLabel.frame = CGRectMake(24.0f, 44.0f + feedH * 0.42f, w - 48.0f, 60.0f);
    self.loginGateView.frame = CGRectMake(0.0f, 44.0f, w, feedH);
    CGFloat cw = MIN(284.0f, w - 32.0f);
    CGFloat ch = 176.0f;
    self.loginGateCard.frame = CGRectMake((w - cw) * 0.5f, MAX(24.0f, (feedH - ch) * 0.44f), cw, ch);
    self.loginGateTitle.frame = CGRectMake(14.0f, 18.0f, cw - 28.0f, 22.0f);
    self.loginGateDesc.frame = CGRectMake(16.0f, 48.0f, cw - 32.0f, 58.0f);
    self.loginGateBtn.frame = CGRectMake(22.0f, 118.0f, cw - 44.0f, 36.0f);
}

- (void)onLoginGateSignInTapped {
    if ([self.delegate respondsToSelector:@selector(feedDidRequestSignIn)]) {
        [self.delegate feedDidRequestSignIn];
    }
}

// ============================================================================
// Loading Feed & Managing Pages
// ============================================================================
- (void)reloadFeedForCurrentSettings {
    [self dismissCommentsSheetAnimated:NO];
    self.playbackEpoch++;
    [self stopPhotoSlideTimer];
    [[TC6VideoCache sharedCache] cancelActiveAndPrefetch];
    [[TC6StreamProxy sharedProxy] cancelActiveStreams];
    [self teardownPlayer];
    [self.videos removeAllObjects];
    for (UIView *v in self.pageViews) [v removeFromSuperview];
    [self.pageViews removeAllObjects];
    self.currentPageIndex = -1;
    self.consecutiveErrorCount = 0;
    self.feedErrorLabel.hidden = YES;

    if (!self.modalClipMode && (self.selectedFeedTab == 0 || self.selectedFeedTab == 1) && ![[TC6Config sharedConfig] isSignedIn]) {
        self.loadingMore = NO;
        [self.feedSpinner stopAnimating];
        BOOL isFriends = (self.selectedFeedTab == 1);
        self.loginGateTitle.text = isFriends ? @"C\u1ea7n \u0111\u0103ng nh\u1eadp (Friends)" : @"C\u1ea7n \u0111\u0103ng nh\u1eadp (Following)";
        self.loginGateDesc.text = isFriends
            ? @"H\u00e3y \u0111\u0103ng nh\u1eadp t\u00e0i kho\u1ea3n TikTok \u0111\u1ec3 xem video t\u1eeb b\u1ea1n b\u00e8 c\u1ee7a b\u1ea1n."
            : @"H\u00e3y \u0111\u0103ng nh\u1eadp t\u00e0i kho\u1ea3n TikTok \u0111\u1ec3 xem video t\u1eeb c\u00e1c k\u00eanh b\u1ea1n \u0111ang theo d\u00f5i.";
        self.loginGateView.hidden = NO;
        return;
    }

    self.loginGateView.hidden = YES;
    self.loadingMore = YES;
    [self.feedSpinner startAnimating];

    NSUInteger myEpoch = self.playbackEpoch;
    NSString *region = [TC6Config sharedConfig].regionCode;
    __weak TC6FeedViewController *weakSelf = self;
    [[TC6TikTokAPI sharedAPI] fetchFeedForTab:self.selectedFeedTab region:region isLoadMore:NO completion:^(NSArray *vids, NSString *errMsg) {
        TC6FeedViewController *strongSelf = weakSelf;
        if (!strongSelf || strongSelf.playbackEpoch != myEpoch) return;
        strongSelf.loadingMore = NO;
        [strongSelf.feedSpinner stopAnimating];
        if (vids.count > 0) {
            [strongSelf appendVideos:vids];
            [strongSelf.pagerScroll setContentOffset:CGPointZero animated:NO];
            [strongSelf activatePageAtIndex:0];
            // TikWM VN occasionally returns only 2-4 videos; immediately top up stack in background!
            if (strongSelf.videos.count < 8) {
                [strongSelf loadMoreIfNeeded];
            }
        } else {
            strongSelf.feedErrorLabel.text = errMsg.length > 0 ? errMsg : @"Kh\u00f4ng t\u1ea3i \u0111\u01b0\u1ee3c video. B\u1ea5m n\u00fat l\u00e0m m\u1edbi g\u00f3c tr\u00ean ph\u1ea3i.";
            strongSelf.feedErrorLabel.hidden = NO;
        }
    }];
}

- (void)loadMoreIfNeeded {
    if (self.modalClipMode || self.loadingMore || self.videos.count > 260) return;
    self.loadingMore = YES;
    NSString *region = [TC6Config sharedConfig].regionCode;
    __weak TC6FeedViewController *weakSelf = self;
    [[TC6TikTokAPI sharedAPI] fetchFeedForTab:self.selectedFeedTab region:region isLoadMore:YES completion:^(NSArray *vids, NSString *errMsg) {
        TC6FeedViewController *strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.loadingMore = NO;
        if (vids.count > 0) {
            [strongSelf appendVideos:vids];
            if (strongSelf.currentPageIndex >= 0) {
                [strongSelf updateMediaWindowForIndex:strongSelf.currentPageIndex];
                [strongSelf prefetchNextVideoAfterIndex:strongSelf.currentPageIndex];
            }
        }
    }];
}

- (void)appendVideos:(NSArray *)newVids {
    CGFloat w = self.pagerScroll.bounds.size.width;
    CGFloat h = self.pagerScroll.bounds.size.height;
    if (w < 100.0f) w = 320.0f;
    if (h < 100.0f) h = 387.0f;
    BOOL muted = [TC6Config sharedConfig].muted;

    for (TC6Video *v in newVids) {
        NSUInteger idx = self.videos.count;
        [self.videos addObject:v];
        TC6VideoPageView *pv = [[TC6VideoPageView alloc] initWithFrame:CGRectMake(0.0f, (CGFloat)idx * h, w, h)];
        pv.tag = (NSInteger)idx;
        [pv configureMetadataWithVideo:v muted:muted];

        [pv.muteBtn addTarget:self action:@selector(onMuteTapped:) forControlEvents:UIControlEventTouchUpInside];
        [pv.likeBtn addTarget:self action:@selector(onLikeTapped:) forControlEvents:UIControlEventTouchUpInside];
        [pv.commentBtn addTarget:self action:@selector(onCommentTapped:) forControlEvents:UIControlEventTouchUpInside];
        [pv.shareBtn addTarget:self action:@selector(onShareTapped:) forControlEvents:UIControlEventTouchUpInside];
        [pv.creatorTapBtn addTarget:self action:@selector(onCreatorTapped:) forControlEvents:UIControlEventTouchUpInside];

        __weak TC6FeedViewController *weakSelf = self;
        __weak TC6VideoPageView *weakPV = pv;
        pv.onScrubChanged = ^(CGFloat fraction, BOOL dragging, BOOL finished) {
            TC6FeedViewController *strongSelf = weakSelf;
            TC6VideoPageView *strongPV = weakPV;
            if (!strongSelf || !strongPV) return;
            [strongSelf handleScrubOnPage:strongPV fraction:fraction dragging:dragging finished:finished];
        };

        UITapGestureRecognizer *tap1 = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onVideoSingleTap:)];
        tap1.numberOfTapsRequired = 1;
        UITapGestureRecognizer *tap2 = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onVideoDoubleTap:)];
        tap2.numberOfTapsRequired = 2;
        [tap1 requireGestureRecognizerToFail:tap2];
        [pv addGestureRecognizer:tap1];
        [pv addGestureRecognizer:tap2];

        [self.pagerScroll addSubview:pv];
        [self.pageViews addObject:pv];
    }
    self.pagerScroll.contentSize = CGSizeMake(w, (CGFloat)self.pageViews.count * h);
}

- (void)updateMediaWindowForIndex:(NSInteger)centerIdx {
    for (NSInteger i = 0; i < (NSInteger)self.pageViews.count; i++) {
        TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)i];
        NSInteger dist = (i >= centerIdx) ? (i - centerIdx) : (centerIdx - i);
        if (dist <= 1) {
            [pv bindMedia];
        } else if (dist > 2) {
            [pv unbindMedia];
        }
    }
}

- (void)applyVideoFitModeFromConfig {
    BOOL fill = [TC6Config sharedConfig].videoFillMode;
    [self.playerSurface playerLayer].videoGravity = fill ? AVLayerVideoGravityResizeAspectFill : AVLayerVideoGravityResizeAspect;
    for (TC6VideoPageView *pv in self.pageViews) {
        [pv applyFitMode:fill];
    }
}

- (void)playSingleVideoModal:(TC6Video *)video {
    if (!video) return;
    self.playbackEpoch++;
    [self stopPhotoSlideTimer];
    [[TC6VideoCache sharedCache] cancelActiveAndPrefetch];
    [[TC6StreamProxy sharedProxy] cancelActiveStreams];
    [self teardownPlayer];
    [self.videos removeAllObjects];
    for (UIView *v in self.pageViews) [v removeFromSuperview];
    [self.pageViews removeAllObjects];
    self.currentPageIndex = -1;
    self.consecutiveErrorCount = 0;
    self.feedErrorLabel.hidden = YES;
    [self appendVideos:[NSArray arrayWithObject:video]];
    [self.pagerScroll setContentOffset:CGPointZero animated:NO];
    [self activatePageAtIndex:0];
}

// ============================================================================
// Photo Slideshow Auto-Advance Timer
// ============================================================================
- (void)stopPhotoSlideTimer {
    [self.photoSlideTimer invalidate];
    self.photoSlideTimer = nil;
}

- (void)startPhotoSlideTimer {
    [self stopPhotoSlideTimer];
    self.photoSlideTimer = [NSTimer scheduledTimerWithTimeInterval:3.4
                                                            target:self
                                                          selector:@selector(onPhotoSlideTick)
                                                          userInfo:nil
                                                           repeats:YES];
}

- (void)onPhotoSlideTick {
    if (!self.screenActive || self.userPaused) return;
    if (self.currentPageIndex >= 0 && self.currentPageIndex < (NSInteger)self.pageViews.count) {
        TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)self.currentPageIndex];
        [pv advancePhotoSlideIfPossible];
    }
}

// ============================================================================
// Hybrid Playback Engine (Short Cache <= 10 MB | Long Stream > 10 MB | Photo+MP3)
// ============================================================================
- (void)teardownPlayer {
    if (self.timeObserver && self.player) {
        [self.player removeTimeObserver:self.timeObserver];
        self.timeObserver = nil;
    }
    if (self.playerItem) {
        @try {
            [self.playerItem removeObserver:self forKeyPath:@"status" context:kTC6StatusCtx];
        } @catch (NSException *ex) {
        }
        [[NSNotificationCenter defaultCenter] removeObserver:self name:AVPlayerItemDidPlayToEndTimeNotification object:self.playerItem];
        self.playerItem = nil;
    }
    if (self.player) {
        [self.player pause];
        self.player = nil;
    }
    [self.playerSurface playerLayer].player = nil;
    [self.playerSurface removeFromSuperview];
}

- (void)applyMuteState:(BOOL)muted {
    if (!self.player) return;
    if ([self.player respondsToSelector:@selector(setMuted:)]) {
        self.player.muted = muted;
        return;
    }
    if (!self.playerItem) return;
    // Primary iOS 4-6 native mute/unmute: toggle AVPlayerItemTrack.enabled directly!
    // (Setting audioMix = nil on iOS 6 leaves volume stuck at 0.0!)
    BOOL toggledTrack = NO;
    for (AVPlayerItemTrack *pt in self.playerItem.tracks) {
        if (pt.assetTrack && [pt.assetTrack.mediaType isEqualToString:AVMediaTypeAudio]) {
            pt.enabled = !muted;
            toggledTrack = YES;
        }
    }
    if (toggledTrack) {
        if (self.playerItem.audioMix != nil) self.playerItem.audioMix = nil;
        return;
    }
    if (self.playerItem.status != AVPlayerItemStatusReadyToPlay) return;
    AVAsset *asset = self.playerItem.asset;
    if (!asset) return;
    NSArray *audioTracks = [asset tracksWithMediaType:AVMediaTypeAudio];
    if (audioTracks.count == 0) return;
    float vol = muted ? 0.0f : 1.0f;
    CMTime cur = self.playerItem.currentTime;
    NSMutableArray *allParams = [NSMutableArray arrayWithCapacity:audioTracks.count];
    for (AVAssetTrack *track in audioTracks) {
        AVMutableAudioMixInputParameters *params = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
        [params setVolume:vol atTime:kCMTimeZero];
        if (CMTIME_IS_NUMERIC(cur) && CMTimeCompare(cur, kCMTimeZero) > 0) {
            [params setVolume:vol atTime:cur];
        }
        [allParams addObject:params];
    }
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = allParams;
    self.playerItem.audioMix = mix;
}

static NSString *TC6FormatClockSec(double secs) {
    if (!isfinite(secs) || secs < 0.0) secs = 0.0;
    NSInteger s = (NSInteger)(secs + 0.5);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(s / 60), (long)(s % 60)];
}

- (void)handleScrubOnPage:(TC6VideoPageView *)pv fraction:(CGFloat)fraction dragging:(BOOL)dragging finished:(BOOL)finished {
    if (!self.player || !self.playerItem) {
        self.isScrubbingActive = NO;
        if (!self.commentsSheet) self.pagerScroll.scrollEnabled = YES;
        return;
    }
    double dur = CMTimeGetSeconds(self.playerItem.duration);
    if (!isfinite(dur) || dur <= 0.2) {
        self.isScrubbingActive = NO;
        if (!self.commentsSheet) self.pagerScroll.scrollEnabled = YES;
        return;
    }
    double targetSec = dur * (double)MAX(0.0f, MIN(1.0f, fraction));
    if (dragging) {
        if (!self.isScrubbingActive) {
            self.isScrubbingActive = YES;
            self.pagerScroll.scrollEnabled = NO;
            [self.player pause];
        }
        // Only update visual scrubber & timestamp at 60fps while dragging (ZERO seek lag!)
        [pv setScrubTimeText:[NSString stringWithFormat:@"%@ / %@", TC6FormatClockSec(targetSec), TC6FormatClockSec(dur)]];
    } else if (finished) {
        [pv setScrubTimeText:nil];
        CMTime t = CMTimeMakeWithSeconds(targetSec, 600);
        __weak TC6FeedViewController *weakSelf = self;
        [self.player seekToTime:t toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL fin) {
            TC6FeedViewController *strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.isScrubbingActive = NO;
            if (!strongSelf.commentsSheet) strongSelf.pagerScroll.scrollEnabled = YES;
            if (strongSelf.screenActive && !strongSelf.userPaused && strongSelf.player) {
                [strongSelf.player play];
            }
        }];
    }
}

- (NSString *)cacheKeyForVideo:(TC6Video *)v fallback:(BOOL)isFallback {
    NSString *base = v.videoId.length > 0 ? v.videoId : [NSString stringWithFormat:@"u%lu", (unsigned long)[v.playURL hash]];
    return isFallback ? [base stringByAppendingString:@"_fb"] : base;
}

- (void)prefetchNextVideoAfterIndex:(NSInteger)idx {
    NSInteger nextIdx = idx + 1;
    if (nextIdx < 0 || nextIdx >= (NSInteger)self.videos.count) return;
    TC6Video *nextV = [self.videos objectAtIndex:(NSUInteger)nextIdx];
    // Only prefetch short videos (<= 10 MB) so we never burn bandwidth prefetching 45 MB videos
    if (![nextV isPhotoSlideshow] && nextV.playURL.length > 0 &&
        (nextV.fileSize == 0 || nextV.fileSize <= kTC6LongVideoThresholdBytes)) {
        NSString *nextKey = [self cacheKeyForVideo:nextV fallback:NO];
        [[TC6VideoCache sharedCache] prefetchVideoKey:nextKey url:nextV.playURL cookieHeader:nextV.mediaCookie];
    }

    NSMutableSet *keep = [NSMutableSet set];
    for (NSInteger i = MAX(0, idx - 1); i <= MIN((NSInteger)self.videos.count - 1, idx + 1); i++) {
        TC6Video *kv = [self.videos objectAtIndex:(NSUInteger)i];
        [keep addObject:[self cacheKeyForVideo:kv fallback:NO]];
        [keep addObject:[self cacheKeyForVideo:kv fallback:YES]];
    }
    [[TC6VideoCache sharedCache] pruneCacheKeepingKeys:keep];
}

- (void)playAssetURL:(NSURL *)assetURL onPageIndex:(NSInteger)idx attachVideoLayer:(BOOL)attachLayer {
    if (idx != self.currentPageIndex || idx < 0 || idx >= (NSInteger)self.pageViews.count) return;
    TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)idx];
    [self teardownPlayer];

    if (attachLayer) {
        pv.videoHostView.frame = pv.bounds;
        self.playerSurface.frame = pv.bounds;
        self.playerSurface.hidden = YES; // Stay hidden until ReadyToPlay so coverView never flashes black!
        [pv.videoHostView addSubview:self.playerSurface];
    }

    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:assetURL options:nil];
    self.playerItem = [AVPlayerItem playerItemWithAsset:asset];
    [self.playerItem addObserver:self forKeyPath:@"status" options:NSKeyValueObservingOptionNew context:kTC6StatusCtx];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onVideoEnded:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification object:self.playerItem];

    self.player = [AVPlayer playerWithPlayerItem:self.playerItem];
    [self applyMuteState:[TC6Config sharedConfig].muted];
    if (attachLayer) {
        [self.playerSurface playerLayer].player = self.player;
    }

    __weak TC6FeedViewController *weakSelf = self;
    self.timeObserver = [self.player addPeriodicTimeObserverForInterval:CMTimeMake(1, 5)
                                                                  queue:dispatch_get_main_queue()
                                                             usingBlock:^(CMTime t) {
        TC6FeedViewController *strongSelf = weakSelf;
        if (!strongSelf || strongSelf.currentPageIndex != idx || strongSelf.isScrubbingActive) return;
        double cur = CMTimeGetSeconds(t);
        double dur = CMTimeGetSeconds(strongSelf.playerItem.duration);
        if (isfinite(cur) && isfinite(dur) && dur > 0.2) {
            [pv setProgressFraction:(CGFloat)(cur / dur)];
        }
    }];

    if (self.screenActive && !self.userPaused) [self.player play];
}

- (void)startPlaybackForPageIndex:(NSInteger)idx useFallback:(BOOL)useFallback {
    if (idx < 0 || idx >= (NSInteger)self.videos.count) return;
    TC6Video *v = [self.videos objectAtIndex:(NSUInteger)idx];
    TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)idx];

    // Lazy-resolve creator profile clips (from embed/@user which only gives videoId + cover initially)
    if (v.playURL.length == 0 && v.imageURLs.count == 0 && v.videoId.length > 0) {
        NSUInteger myEpoch = self.playbackEpoch;
        [pv.spinner startAnimating];
        [pv setLoadingStatusText:@"\u0110ang l\u1ea5y link clip..."];
        __weak TC6FeedViewController *weakSelf = self;
        [[TC6TikTokAPI sharedAPI] resolveVideoById:v.videoId authorUniqueId:v.authorUniqueId completion:^(TC6Video *resolved, NSString *errMsg) {
            TC6FeedViewController *strongSelf = weakSelf;
            if (!strongSelf || strongSelf.playbackEpoch != myEpoch || strongSelf.currentPageIndex != idx) return;
            [pv.spinner stopAnimating];
            [pv setLoadingStatusText:nil];
            if (resolved) {
                v.playURL = resolved.playURL;
                v.fallbackPlayURL = resolved.fallbackPlayURL;
                v.musicURL = resolved.musicURL;
                v.imageURLs = resolved.imageURLs;
                v.fileSize = resolved.fileSize;
                v.duration = resolved.duration;
                v.likeCount = resolved.likeCount;
                v.commentCount = resolved.commentCount;
                v.shareCount = resolved.shareCount;
                if (resolved.playCount > 0.5) v.playCount = resolved.playCount;
                if (resolved.musicTitle.length > 0) v.musicTitle = resolved.musicTitle;
                if (resolved.title.length > 0) v.title = resolved.title;
                [pv configureMetadataWithVideo:v muted:[TC6Config sharedConfig].muted];
                [pv bindMedia];
                [strongSelf startPlaybackForPageIndex:idx useFallback:NO];
            } else {
                [strongSelf handlePlaybackFailureAtIndex:idx reason:(errMsg.length > 0 ? errMsg : @"Kh\u00f4ng l\u1ea5y \u0111\u01b0\u1ee3c clip")];
            }
        }];
        return;
    }

    // MODE 1: TikTok Photo Slideshow (Images + MP3 Soundtrack!)
    if ([v isPhotoSlideshow]) {
        self.currentUsingStream = NO;
        [pv.spinner stopAnimating];
        [pv setLoadingStatusText:nil];
        [self startPhotoSlideTimer];
        self.consecutiveErrorCount = 0;

        NSString *audioURL = (v.musicURL.length > 0) ? v.musicURL : v.playURL;
        if (audioURL.length > 0) {
            NSString *key = [self cacheKeyForVideo:v fallback:NO];
            NSUInteger myEpoch = self.playbackEpoch;
            __weak TC6FeedViewController *weakSelf = self;
            [[TC6VideoCache sharedCache] fetchMediaKey:key url:audioURL cookieHeader:v.mediaCookie isAudio:YES progress:nil completion:^(NSURL *localAudio, NSString *err) {
                TC6FeedViewController *strongSelf = weakSelf;
                if (!strongSelf || strongSelf.playbackEpoch != myEpoch || strongSelf.currentPageIndex != idx) return;
                if (localAudio) {
                    [strongSelf playAssetURL:localAudio onPageIndex:idx attachVideoLayer:NO];
                }
                [strongSelf prefetchNextVideoAfterIndex:idx];
            }];
        } else {
            [self prefetchNextVideoAfterIndex:idx];
        }
        return;
    }

    NSString *targetURL = useFallback ? v.fallbackPlayURL : v.playURL;
    if (targetURL.length == 0) {
        [pv.spinner stopAnimating];
        [pv setLoadingStatusText:nil];
        [self handlePlaybackFailureAtIndex:idx reason:@"Kh\u00f4ng c\u00f3 link video"];
        return;
    }

    // MODE 2: Long Videos (> 10 MB, e.g. 38-47 MB recaps) -> Instant-Cancel Stream Proxy!
    if (v.fileSize > kTC6LongVideoThresholdBytes) {
        self.currentUsingStream = YES;
        self.currentStaticSingleFrame = NO;
        NSURL *streamURL = [[TC6StreamProxy sharedProxy] streamURLForRemoteURL:targetURL cookieHeader:v.mediaCookie];
        if (!streamURL) {
            [self handlePlaybackFailureAtIndex:idx reason:@"L\u1ed7i proxy stream"];
            return;
        }
        [pv.spinner startAnimating];
        [pv setLoadingStatusText:[NSString stringWithFormat:@"Stream video d\u00e0i (%lu MB)...",
                                  (unsigned long)(v.fileSize / (1024 * 1024))]];
        [self playAssetURL:streamURL onPageIndex:idx attachVideoLayer:YES];
        return;
    }

    // MODE 3: Standard Short Videos (<= 10 MB) -> 1-Connection Local MP4 Cache + Prefetch!
    self.currentUsingStream = NO;
    NSString *key = [self cacheKeyForVideo:v fallback:useFallback];
    NSURL *cached = [[TC6VideoCache sharedCache] cachedFileURLForKey:key isAudio:NO];
    if (cached) {
        [pv.spinner stopAnimating];
        [pv setLoadingStatusText:nil];
        BOOL staticFrame = TC6MP4FileIsSingleStaticFrame(cached.path);
        self.currentStaticSingleFrame = staticFrame;
        [self playAssetURL:cached onPageIndex:idx attachVideoLayer:!staticFrame];
        [self prefetchNextVideoAfterIndex:idx];
        return;
    }

    NSUInteger myEpoch = self.playbackEpoch;
    [pv.spinner startAnimating];
    [pv setLoadingStatusText:useFallback ? @"Th\u1eed lu\u1ed3ng ph\u1ee5..." : @"\u0110ang t\u1ea3i video..."];

    __weak TC6FeedViewController *weakSelf = self;
    [[TC6VideoCache sharedCache] fetchMediaKey:key url:targetURL cookieHeader:v.mediaCookie isAudio:NO progress:^(float frac) {
        TC6FeedViewController *strongSelf = weakSelf;
        if (!strongSelf || strongSelf.playbackEpoch != myEpoch || strongSelf.currentPageIndex != idx) return;
        int pct = (int)(frac * 100.0f);
        [pv setLoadingStatusText:[NSString stringWithFormat:@"\u0110ang t\u1ea3i %d%%...", pct]];
    } completion:^(NSURL *localFileURL, NSString *errorMsg) {
        TC6FeedViewController *strongSelf = weakSelf;
        if (!strongSelf || strongSelf.playbackEpoch != myEpoch || strongSelf.currentPageIndex != idx) return;
        [pv.spinner stopAnimating];
        [pv setLoadingStatusText:nil];
        if (localFileURL) {
            BOOL staticFrame = TC6MP4FileIsSingleStaticFrame(localFileURL.path);
            strongSelf.currentStaticSingleFrame = staticFrame;
            [strongSelf playAssetURL:localFileURL onPageIndex:idx attachVideoLayer:!staticFrame];
            [strongSelf prefetchNextVideoAfterIndex:idx];
        } else if (!useFallback && v.fallbackPlayURL.length > 0) {
            strongSelf.currentTriedFallback = YES;
            [strongSelf startPlaybackForPageIndex:idx useFallback:YES];
        } else {
            [strongSelf handlePlaybackFailureAtIndex:idx reason:(errorMsg.length > 0 ? errorMsg : @"L\u1ed7i t\u1ea3i")];
        }
    }];
}

- (void)handlePlaybackFailureAtIndex:(NSInteger)idx reason:(NSString *)reason {
    if (idx != self.currentPageIndex) return;
    self.consecutiveErrorCount++;
    NSString *msg = reason.length > 0
        ? [NSString stringWithFormat:@"L\u1ed7i (%@) - chuy\u1ec3n ti\u1ebfp...", reason]
        : @"Video l\u1ed7i - chuy\u1ec3n ti\u1ebfp...";
    [self showToast:msg];

    if (self.consecutiveErrorCount <= 2 && idx + 1 < (NSInteger)self.videos.count) {
        NSUInteger myEpoch = self.playbackEpoch;
        __weak TC6FeedViewController *weakSelf = self;
        dispatch_time_t when = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(650LL * NSEC_PER_MSEC));
        dispatch_after(when, dispatch_get_main_queue(), ^{
            TC6FeedViewController *strongSelf = weakSelf;
            if (!strongSelf || strongSelf.playbackEpoch != myEpoch || strongSelf.currentPageIndex != idx) return;
            CGFloat h = strongSelf.pagerScroll.bounds.size.height;
            if (h > 50.0f && idx + 1 < (NSInteger)strongSelf.videos.count) {
                [strongSelf.pagerScroll setContentOffset:CGPointMake(0.0f, (CGFloat)(idx + 1) * h) animated:YES];
                [strongSelf activatePageAtIndex:(idx + 1)];
            }
        });
    }
}

- (void)activatePageAtIndex:(NSInteger)idx {
    if (idx < 0 || idx >= (NSInteger)self.videos.count) return;
    if (idx == self.currentPageIndex && (self.player || self.photoSlideTimer)) return;

    self.playbackEpoch++;
    [self stopPhotoSlideTimer];
    [[TC6StreamProxy sharedProxy] cancelActiveStreams];
    [self teardownPlayer];
    if (self.currentPageIndex >= 0 && self.currentPageIndex < (NSInteger)self.pageViews.count) {
        TC6VideoPageView *oldPV = [self.pageViews objectAtIndex:(NSUInteger)self.currentPageIndex];
        [oldPV.spinner stopAnimating];
        [oldPV setLoadingStatusText:nil];
    }

    self.currentPageIndex = idx;
    self.currentTriedFallback = NO;
    self.currentUsingStream = NO;
    self.currentStaticSingleFrame = NO;
    self.userPaused = NO;

    TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)idx];
    pv.pausedGlyph.hidden = YES;

    [self updateMediaWindowForIndex:idx];
    [self startPlaybackForPageIndex:idx useFallback:NO];

    // Check creator's LIVE status in background (cached per session) -> lights up red ring around avatar!
    TC6Video *curV = [self.videos objectAtIndex:(NSUInteger)idx];
    if (curV.authorUniqueId.length > 0 && !curV.authorIsLive) {
        NSString *auId = [curV.authorUniqueId copy];
        __weak TC6FeedViewController *weakSelf = self;
        [[TC6TikTokAPI sharedAPI] checkCreatorLiveStatus:auId completion:^(BOOL isLive) {
            TC6FeedViewController *strongSelf = weakSelf;
            if (!strongSelf || !isLive) return;
            curV.authorIsLive = YES;
            if (idx < (NSInteger)strongSelf.pageViews.count) {
                TC6VideoPageView *p = [strongSelf.pageViews objectAtIndex:(NSUInteger)idx];
                if (p.video == curV) [p updateLiveBadge:YES];
            }
        }];
    }

    if (idx >= (NSInteger)self.videos.count - 5) {
        [self loadMoreIfNeeded];
    }
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context == kTC6StatusCtx && object == self.playerItem) {
        AVPlayerItemStatus st = self.playerItem.status;
        NSError *itemErr = self.playerItem.error;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (object != self.playerItem) return;
            NSInteger idx = self.currentPageIndex;
            if (idx >= 0 && idx < (NSInteger)self.pageViews.count) {
                TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)idx];
                [pv.spinner stopAnimating];
                [pv setLoadingStatusText:nil];
            }
            if (st == AVPlayerItemStatusReadyToPlay) {
                if (idx >= 0 && idx < (NSInteger)self.videos.count) {
                    TC6Video *v = [self.videos objectAtIndex:(NSUInteger)idx];
                    if (![v isPhotoSlideshow] && !self.currentStaticSingleFrame) {
                        // Only fail immediately on local files when video tracks are explicitly populated AND unplayable!
                        // (On iOS 6 HTTP streams, asset.tracks is often empty at ReadyToPlay even for valid H.264!)
                        if (!self.currentUsingStream) {
                            NSArray *vTracks = [self.playerItem.asset tracksWithMediaType:AVMediaTypeVideo];
                            if (vTracks.count > 0) {
                                BOOL hasPlayableVideo = NO;
                                for (AVAssetTrack *vt in vTracks) {
                                    if (vt.playable) { hasPlayableVideo = YES; break; }
                                }
                                if (!hasPlayableVideo) {
                                    [[TC6VideoCache sharedCache] removeCachedFileForKey:[self cacheKeyForVideo:v fallback:self.currentTriedFallback] isAudio:NO];
                                    if (!self.currentTriedFallback && v.fallbackPlayURL.length > 0) {
                                        self.currentTriedFallback = YES;
                                        [self startPlaybackForPageIndex:idx useFallback:YES];
                                        return;
                                    }
                                    [self handlePlaybackFailureAtIndex:idx reason:@"Codec kh\u00f4ng h\u1ed7 tr\u1ee3"];
                                    return;
                                }
                            }
                        }
                        self.playerSurface.hidden = NO;
                        // Verify presentationSize only AFTER playback has actually progressed past 0.3s
                        NSUInteger myEpoch = self.playbackEpoch;
                        int64_t delayMs = self.currentUsingStream ? 2600LL : 1100LL;
                        __weak TC6FeedViewController *weakSelf = self;
                        dispatch_time_t chk = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delayMs * NSEC_PER_MSEC));
                        dispatch_after(chk, dispatch_get_main_queue(), ^{
                            TC6FeedViewController *strongSelf = weakSelf;
                            if (!strongSelf || strongSelf.playbackEpoch != myEpoch || strongSelf.currentPageIndex != idx) return;
                            if (!strongSelf.playerItem) return;
                            double playedSec = CMTimeGetSeconds(strongSelf.playerItem.currentTime);
                            CGSize ps = strongSelf.playerItem.presentationSize;
                            if (isfinite(playedSec) && playedSec > 0.35 && (ps.width < 16.0f || ps.height < 16.0f)) {
                                if (!strongSelf.currentUsingStream) {
                                    [[TC6VideoCache sharedCache] removeCachedFileForKey:[strongSelf cacheKeyForVideo:v fallback:strongSelf.currentTriedFallback] isAudio:NO];
                                }
                                if (!strongSelf.currentTriedFallback && v.fallbackPlayURL.length > 0) {
                                    strongSelf.currentTriedFallback = YES;
                                    [strongSelf startPlaybackForPageIndex:idx useFallback:YES];
                                } else {
                                    [strongSelf handlePlaybackFailureAtIndex:idx reason:@"Ch\u1ec9 c\u00f3 ti\u1ebfng / l\u1ed7i h\u00ecnh"];
                                }
                            }
                        });
                    }
                }
                self.consecutiveErrorCount = 0;
                [self applyMuteState:[TC6Config sharedConfig].muted];
                if (self.screenActive && !self.userPaused) [self.player play];
            } else if (st == AVPlayerItemStatusFailed) {
                if (idx >= 0 && idx < (NSInteger)self.videos.count) {
                    TC6Video *v = [self.videos objectAtIndex:(NSUInteger)idx];
                    if ([v isPhotoSlideshow]) {
                        // Photos still display fine even if background audio failed
                        return;
                    }
                    if (!self.currentUsingStream) {
                        [[TC6VideoCache sharedCache] removeCachedFileForKey:[self cacheKeyForVideo:v fallback:self.currentTriedFallback] isAudio:NO];
                    }
                    if (!self.currentTriedFallback && v.fallbackPlayURL.length > 0) {
                        self.currentTriedFallback = YES;
                        [self startPlaybackForPageIndex:idx useFallback:YES];
                        return;
                    }
                }
                NSString *errCode = itemErr ? [NSString stringWithFormat:@"AV %ld", (long)itemErr.code] : @"AVPlayer";
                [self handlePlaybackFailureAtIndex:idx reason:errCode];
            }
        });
    } else {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

- (void)onVideoEnded:(NSNotification *)note {
    if (note.object == self.playerItem && self.player) {
        [self.player seekToTime:kCMTimeZero];
        if (self.screenActive && !self.userPaused) [self.player play];
    }
}

- (void)pausePlayback {
    [self dismissCommentsSheetAnimated:NO];
    self.screenActive = NO;
    if (self.player) [self.player pause];
}

- (void)resumePlaybackIfActive {
    self.screenActive = YES;
    if (self.player && !self.userPaused) [self.player play];
}

// ============================================================================
// Scroll & Interactions
// ============================================================================
- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (scrollView != self.pagerScroll) return;
    CGFloat h = MAX(1.0f, scrollView.bounds.size.height);
    NSInteger page = (NSInteger)lroundf(scrollView.contentOffset.y / h);
    self.consecutiveErrorCount = 0;
    [self activatePageAtIndex:page];
    if (page >= (NSInteger)self.videos.count - 4) {
        [self loadMoreIfNeeded];
    }
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (scrollView != self.pagerScroll) return;
    if (scrollView.contentOffset.y + scrollView.bounds.size.height >= scrollView.contentSize.height - 20.0f) {
        [self loadMoreIfNeeded];
    }
    if (!decelerate) [self scrollViewDidEndDecelerating:scrollView];
}

- (void)onSearchTapped {
    if ([self.delegate respondsToSelector:@selector(feedDidTapSearchButton)]) {
        [self.delegate feedDidTapSearchButton];
    }
}

- (void)onSegmentTapped:(UIButton *)btn {
    if (self.selectedFeedTab == btn.tag) return;
    self.selectedFeedTab = btn.tag;
    [self updateSegmentStyles];
    [self reloadFeedForCurrentSettings];
}

- (void)onVideoSingleTap:(UITapGestureRecognizer *)gr {
    if (self.isScrubbingActive) return;
    CGPoint pt = [gr locationInView:gr.view];
    if (pt.y >= gr.view.bounds.size.height - 30.0f) return;
    self.userPaused = !self.userPaused;
    if (self.player) {
        if (self.userPaused) [self.player pause];
        else [self.player play];
    }
    if (self.currentPageIndex >= 0 && self.currentPageIndex < (NSInteger)self.pageViews.count) {
        TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)self.currentPageIndex];
        pv.pausedGlyph.hidden = !self.userPaused;
    }
}

- (void)onVideoDoubleTap:(UITapGestureRecognizer *)gr {
    if (self.currentPageIndex < 0 || self.currentPageIndex >= (NSInteger)self.videos.count) return;
    TC6Video *v = [self.videos objectAtIndex:(NSUInteger)self.currentPageIndex];
    TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)self.currentPageIndex];
    if (![[TC6Store sharedStore] isVideoFavorited:v.videoId]) {
        [[TC6Store sharedStore] toggleFavoriteVideo:v];
        [pv updateLikeState:YES];
    }
    [self showToast:@"\u2665 \u0110\u00e3 l\u01b0u v\u00e0o Favorites"];
}

- (void)onMuteTapped:(UIButton *)btn {
    TC6Config *cfg = [TC6Config sharedConfig];
    cfg.muted = !cfg.muted;
    [cfg save];
    [self applyMuteState:cfg.muted];
    for (TC6VideoPageView *pv in self.pageViews) [pv updateMuteState:cfg.muted];
}

- (void)onLikeTapped:(UIButton *)btn {
    if (self.currentPageIndex < 0 || self.currentPageIndex >= (NSInteger)self.videos.count) return;
    TC6Video *v = [self.videos objectAtIndex:(NSUInteger)self.currentPageIndex];
    TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)self.currentPageIndex];
    BOOL liked = [[TC6Store sharedStore] toggleFavoriteVideo:v];
    [pv updateLikeState:liked];
    [self showToast:(liked ? @"\u2665 \u0110\u00e3 th\u00eam v\u00e0o Favorites" : @"\u0110\u00e3 b\u1ecf kh\u1ecfi Favorites")];
}

- (void)dismissCommentsSheetAnimated:(BOOL)animated {
    if (!self.commentsSheet) return;
    TC6CommentsSheetView *sheet = self.commentsSheet;
    self.commentsSheet = nil;
    [sheet prepareForClose];

    TC6VideoPageView *pv = (self.currentPageIndex >= 0 && self.currentPageIndex < (NSInteger)self.pageViews.count)
        ? [self.pageViews objectAtIndex:(NSUInteger)self.currentPageIndex] : nil;

    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat feedH = MAX(100.0f, h - 44.0f);

    void (^restoreLayout)(void) = ^{
        self.topBarView.alpha = 1.0f;
        self.pagerScroll.frame = CGRectMake(0.0f, 44.0f, w, feedH);
        if (pv) {
            pv.coverView.frame = pv.bounds;
            pv.videoHostView.frame = pv.bounds;
            pv.photoScroll.frame = pv.bounds;
            self.playerSurface.frame = pv.bounds;
        }
        CGRect f = sheet.sheetPanel.frame;
        f.origin.y = sheet.bounds.size.height;
        sheet.sheetPanel.frame = f;
    };

    if (animated) {
        __weak TC6FeedViewController *weakSelf = self;
        [UIView animateWithDuration:0.24 animations:restoreLayout completion:^(BOOL finished) {
            [sheet removeFromSuperview];
            if (weakSelf && !weakSelf.commentsSheet) {
                weakSelf.pagerScroll.scrollEnabled = YES;
            }
        }];
    } else {
        restoreLayout();
        [sheet removeFromSuperview];
        self.pagerScroll.scrollEnabled = YES;
    }
}

- (void)onCommentTapped:(UIButton *)btn {
    if (self.currentPageIndex < 0 || self.currentPageIndex >= (NSInteger)self.videos.count) return;
    if (self.commentsSheet) {
        [self dismissCommentsSheetAnimated:YES];
        return;
    }

    TC6Video *v = [self.videos objectAtIndex:(NSUInteger)self.currentPageIndex];
    TC6VideoPageView *pv = [self.pageViews objectAtIndex:(NSUInteger)self.currentPageIndex];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat feedH = MAX(100.0f, h - 44.0f);
    CGFloat topVideoH = floorf(h * 0.36f); // Video shrinks neatly into upper ~36% while continuing to play!

    TC6CommentsSheetView *sheet = [[TC6CommentsSheetView alloc] initWithFrame:self.view.bounds
                                                                        video:v
                                                               topVideoHeight:topVideoH];
    __weak TC6FeedViewController *weakSelf = self;
    sheet.onRequestClose = ^{
        [weakSelf dismissCommentsSheetAnimated:YES];
    };

    // Start off-screen at bottom and slide smoothly up
    CGRect finalPanelFrame = sheet.sheetPanel.frame;
    CGRect startPanelFrame = finalPanelFrame;
    startPanelFrame.origin.y = h;
    sheet.sheetPanel.frame = startPanelFrame;

    self.commentsSheet = sheet;
    self.pagerScroll.scrollEnabled = NO;
    [self.view addSubview:sheet];

    [UIView animateWithDuration:0.26 animations:^{
        self.topBarView.alpha = 0.0f;
        self.pagerScroll.frame = CGRectMake(0.0f, 0.0f, w, feedH);
        sheet.sheetPanel.frame = finalPanelFrame;
        CGRect miniFrame = CGRectMake(0.0f, 0.0f, w, topVideoH);
        pv.coverView.frame = miniFrame;
        pv.videoHostView.frame = miniFrame;
        pv.photoScroll.frame = miniFrame;
        self.playerSurface.frame = pv.videoHostView.bounds;
    }];
}

- (void)onModalBackTapped {
    [self dismissCommentsSheetAnimated:NO];
    [self stopPhotoSlideTimer];
    [[TC6VideoCache sharedCache] cancelActiveAndPrefetch];
    [[TC6StreamProxy sharedProxy] cancelActiveStreams];
    [self teardownPlayer];
    void (^cb)(void) = self.onModalDismiss;
    self.onModalDismiss = nil;
    [self dismissViewControllerAnimated:YES completion:^{
        if (cb) cb();
    }];
}

- (void)onCreatorTapped:(UIButton *)btn {
    if (self.modalClipMode) {
        [self onModalBackTapped];
        return;
    }
    if (self.currentPageIndex < 0 || self.currentPageIndex >= (NSInteger)self.videos.count) return;
    TC6Video *v = [self.videos objectAtIndex:(NSUInteger)self.currentPageIndex];
    if (v.authorUniqueId.length == 0) return;
    if ([self.delegate respondsToSelector:@selector(feedDidTapCreatorUniqueId:fallbackNickname:fallbackAvatarURL:)]) {
        [self.delegate feedDidTapCreatorUniqueId:v.authorUniqueId
                                fallbackNickname:v.authorNickname
                               fallbackAvatarURL:v.authorAvatarURL];
    }
}

- (void)onShareTapped:(UIButton *)btn {
    if (self.currentPageIndex < 0 || self.currentPageIndex >= (NSInteger)self.videos.count) return;
    TC6Video *v = [self.videos objectAtIndex:(NSUInteger)self.currentPageIndex];
    NSString *link = [NSString stringWithFormat:@"https://www.tiktok.com/@%@/video/%@", v.authorUniqueId, v.videoId];
    [UIPasteboard generalPasteboard].string = link;
    [self showToast:@"\u0110\u00e3 sao ch\u00e9p link TikTok!"];
}

- (void)showToast:(NSString *)text {
    CGFloat w = self.view.bounds.size.width;
    self.toastLabel.text = text;
    self.toastLabel.frame = CGRectMake((w - 260.0f) * 0.5f, 58.0f, 260.0f, 28.0f);
    self.toastLabel.alpha = 1.0f;
    [UIView animateWithDuration:0.45 delay:1.4 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.toastLabel.alpha = 0.0f;
    } completion:nil];
}

- (BOOL)shouldAutorotate { return NO; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }

@end

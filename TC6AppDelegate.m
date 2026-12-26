#import "TC6AppDelegate.h"
#import "TC6Net.h"
#import "TC6Model.h"
#import "TC6UIStyle.h"
#import "TC6FeedViewController.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

// Helper to build classic iOS 6 slate-blue embossed nav bar (Screenshots 2 & 3!)
static UIImageView *TC6MakeClassicBlueNavBar(NSString *title, UIButton **leftBackBtnOut, id target, SEL backSel) {
    UIImageView *bar = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, 44.0f)];
    bar.image = TC6GlossyBlueBarImage(44.0f);
    bar.userInteractionEnabled = YES;

    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(72.0f, 0.0f, 176.0f, 44.0f)];
    lbl.tag = 900;
    lbl.font = [UIFont boldSystemFontOfSize:19.0f];
    lbl.textColor = [UIColor whiteColor];
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.backgroundColor = [UIColor clearColor];
    lbl.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.55f];
    lbl.shadowOffset = CGSizeMake(0.0f, -1.0f);
    lbl.text = title;
    lbl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [bar addSubview:lbl];

    if (leftBackBtnOut && target && backSel) {
        UIButton *bk = [UIButton buttonWithType:UIButtonTypeCustom];
        bk.frame = CGRectMake(8.0f, 7.0f, 64.0f, 30.0f);
        bk.titleLabel.font = [UIFont boldSystemFontOfSize:12.5f];
        bk.layer.cornerRadius = 5.0f;
        bk.layer.borderWidth = 1.0f;
        bk.layer.borderColor = [UIColor colorWithWhite:0.0f alpha:0.35f].CGColor;
        bk.backgroundColor = [UIColor colorWithRed:0.30f green:0.42f blue:0.58f alpha:0.90f];
        [bk setTitle:@"\u2039 Back" forState:UIControlStateNormal];
        [bk setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [bk addTarget:target action:backSel forControlEvents:UIControlEventTouchUpInside];
        [bar addSubview:bk];
        *leftBackBtnOut = bk;
    }
    return bar;
}

static void TC6LayoutClassicNavBar(UIImageView *bar, CGFloat width) {
    bar.frame = CGRectMake(0.0f, 0.0f, width, 44.0f);
    UIView *titleLbl = [bar viewWithTag:900];
    if (titleLbl) {
        titleLbl.frame = CGRectMake(72.0f, 0.0f, MAX(80.0f, width - 144.0f), 44.0f);
    }
}

// ============================================================================
// QR Code Sign-In & Keychain sessionid Controller (Classic iOS 6 Pinstripe!)
// ============================================================================
@interface TC6QRLoginViewController : UIViewController <UIAlertViewDelegate>
@property (nonatomic, strong) UIImageView *navBar;
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UIImageView *qrImageView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *refreshQRBtn;
@property (nonatomic, strong) UIButton *pasteSidBtn;
@property (nonatomic, strong) UIButton *signOutBtn;
@property (nonatomic, copy) NSString *currentToken;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, strong) UIAlertView *sidAlert;
@end

@implementation TC6QRLoginViewController

- (void)dealloc {
    [self stopPolling];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = TC6PinstripeBackgroundColor();

    UIButton *bk = nil;
    self.navBar = TC6MakeClassicBlueNavBar(@"Sign in", &bk, self, @selector(onBack));
    [self.view addSubview:self.navBar];

    self.cardView = [[UIView alloc] initWithFrame:CGRectZero];
    self.cardView.backgroundColor = [UIColor whiteColor];
    self.cardView.layer.cornerRadius = 10.0f;
    self.cardView.layer.borderWidth = 1.0f;
    self.cardView.layer.borderColor = [UIColor colorWithWhite:0.68f alpha:1.0f].CGColor;
    [self.view addSubview:self.cardView];

    self.qrImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.qrImageView.contentMode = UIViewContentModeScaleAspectFit;
    self.qrImageView.backgroundColor = [UIColor colorWithWhite:0.96f alpha:1.0f];
    [self.cardView addSubview:self.qrImageView];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.spinner.hidesWhenStopped = YES;
    [self.cardView addSubview:self.spinner];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.statusLabel.font = [UIFont systemFontOfSize:12.5f];
    self.statusLabel.textColor = [UIColor colorWithRed:0.28f green:0.33f blue:0.42f alpha:1.0f];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.numberOfLines = 2;
    self.statusLabel.backgroundColor = [UIColor clearColor];
    [self.cardView addSubview:self.statusLabel];

    self.refreshQRBtn = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    [self.refreshQRBtn setTitle:@"L\u1ea5y m\u00e3 QR m\u1edbi" forState:UIControlStateNormal];
    [self.refreshQRBtn addTarget:self action:@selector(loadQRCode) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.refreshQRBtn];

    self.pasteSidBtn = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    [self.pasteSidBtn setTitle:@"Nh\u1eadp sessionid th\u1ee7 c\u00f4ng" forState:UIControlStateNormal];
    [self.pasteSidBtn addTarget:self action:@selector(onPasteSessionID) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.pasteSidBtn];

    self.signOutBtn = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    [self.signOutBtn setTitle:@"\u0110\u0103ng xu\u1ea5t (X\u00f3a Keychain)" forState:UIControlStateNormal];
    [self.signOutBtn setTitleColor:[UIColor colorWithRed:0.80f green:0.12f blue:0.16f alpha:1.0f] forState:UIControlStateNormal];
    [self.signOutBtn addTarget:self action:@selector(onSignOut) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.signOutBtn];

    [self updateButtonsForSignInState];
    [self loadQRCode];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    TC6LayoutClassicNavBar(self.navBar, w);

    self.cardView.frame = CGRectMake(18.0f, 56.0f, w - 36.0f, 224.0f);
    CGFloat cw = self.cardView.bounds.size.width;
    self.qrImageView.frame = CGRectMake((cw - 166.0f) * 0.5f, 14.0f, 166.0f, 166.0f);
    self.spinner.center = self.qrImageView.center;
    self.statusLabel.frame = CGRectMake(10.0f, 184.0f, cw - 20.0f, 34.0f);

    self.refreshQRBtn.frame = CGRectMake(18.0f, 290.0f, w - 36.0f, 36.0f);
    self.pasteSidBtn.frame = CGRectMake(18.0f, 334.0f, w - 36.0f, 36.0f);
    self.signOutBtn.frame = CGRectMake(18.0f, 378.0f, w - 36.0f, 36.0f);
}

- (void)updateButtonsForSignInState {
    self.signOutBtn.hidden = ![[TC6Config sharedConfig] isSignedIn];
}

- (void)stopPolling {
    [self.pollTimer invalidate];
    self.pollTimer = nil;
}

- (void)onBack {
    [self stopPolling];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)loadQRCode {
    [self stopPolling];
    self.qrImageView.image = nil;
    self.currentToken = nil;
    self.statusLabel.text = @"\u0110ang t\u1ea1o m\u00e3 QR qua mbedTLS...";
    [self.spinner startAnimating];

    __weak TC6QRLoginViewController *weakSelf = self;
    [[TC6TikTokAPI sharedAPI] requestQRCodeWithCompletion:^(UIImage *qrImage, NSString *token, NSString *errMsg) {
        TC6QRLoginViewController *strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf.spinner stopAnimating];
        if (qrImage && token.length > 0) {
            strongSelf.qrImageView.image = qrImage;
            strongSelf.currentToken = token;
            strongSelf.statusLabel.text = @"M\u1edf TikTok tr\u00ean \u0111i\u1ec7n tho\u1ea1i kh\u00e1c \u0111\u1ec3 qu\u00e9t m\u00e3 QR n\u00e0y.";
            strongSelf.pollTimer = [NSTimer scheduledTimerWithTimeInterval:2.5
                                                                    target:strongSelf
                                                                  selector:@selector(onPollTimer)
                                                                  userInfo:nil
                                                                   repeats:YES];
        } else {
            strongSelf.statusLabel.text = errMsg.length > 0 ? errMsg : @"Kh\u00f4ng l\u1ea5y \u0111\u01b0\u1ee3c m\u00e3 QR.";
        }
    }];
}

- (void)onPollTimer {
    if (self.currentToken.length == 0) return;
    NSString *tok = [self.currentToken copy];
    __weak TC6QRLoginViewController *weakSelf = self;
    [[TC6TikTokAPI sharedAPI] pollQRToken:tok completion:^(NSString *status, NSString *sessionId, NSString *errMsg) {
        TC6QRLoginViewController *strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf.currentToken isEqualToString:tok]) return;
        if ([status isEqualToString:@"scanned"]) {
            strongSelf.statusLabel.text = @"\u0110\u00e3 qu\u00e9t! B\u1ea5m X\u00e1c nh\u1eadn \u0111\u0103ng nh\u1eadp tr\u00ean m\u00e1y kia...";
        } else if ([status isEqualToString:@"confirmed"]) {
            [strongSelf stopPolling];
            if (sessionId.length > 8) {
                [[TC6Config sharedConfig] saveSessionId:sessionId username:@"TikTok Account"];
                strongSelf.statusLabel.text = @"\u0110\u0103ng nh\u1eadp th\u00e0nh c\u00f4ng! \u0110\u00e3 l\u01b0u sessionid v\u00e0o Keychain.";
                [strongSelf updateButtonsForSignInState];
            } else {
                strongSelf.statusLabel.text = @"\u0110\u00e3 x\u00e1c nh\u1eadn nh\u01b0ng ch\u01b0a nh\u1eadn \u0111\u01b0\u1ee3c cookie sessionid.";
            }
        } else if ([status isEqualToString:@"expired"] || [status isEqualToString:@"refused"]) {
            [strongSelf stopPolling];
            strongSelf.statusLabel.text = @"M\u00e3 QR \u0111\u00e3 h\u1ebft h\u1ea1n. B\u1ea5m L\u1ea5y m\u00e3 QR m\u1edbi.";
        }
    }];
}

- (void)onPasteSessionID {
    UIAlertView *al = [[UIAlertView alloc] initWithTitle:@"Nh\u1eadp TikTok sessionid"
                                                 message:@"D\u00e1n gi\u00e1 tr\u1ecb cookie sessionid (l\u01b0u an to\u00e0n trong iOS Keychain):"
                                                delegate:self
                                       cancelButtonTitle:@"H\u1ee7y"
                                       otherButtonTitles:@"L\u01b0u", nil];
    al.alertViewStyle = UIAlertViewStylePlainTextInput;
    [al textFieldAtIndex:0].text = [[TC6Config sharedConfig] sessionId];
    self.sidAlert = al;
    [al show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (alertView == self.sidAlert && buttonIndex == 1) {
        NSString *sid = [[alertView textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (sid.length > 8) {
            [[TC6Config sharedConfig] saveSessionId:sid username:@"Signed in (Keychain)"];
            self.statusLabel.text = @"\u0110\u00e3 l\u01b0u sessionid v\u00e0o iOS Keychain!";
            [self updateButtonsForSignInState];
        }
    }
}

- (void)onSignOut {
    [[TC6Config sharedConfig] signOut];
    self.statusLabel.text = @"\u0110\u00e3 \u0111\u0103ng xu\u1ea5t v\u00e0 x\u00f3a sessionid kh\u1ecfi Keychain.";
    [self updateButtonsForSignInState];
}

@end

// ============================================================================
// Region Picker Controller (Classic iOS 6 Pinstripe Grouped List!)
// ============================================================================
@interface TC6RegionPickerController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIImageView *navBar;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) void (^onRegionChanged)(void);
@end

@implementation TC6RegionPickerController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = TC6PinstripeBackgroundColor();
    UIButton *bk = nil;
    self.navBar = TC6MakeClassicBlueNavBar(@"Feed region", &bk, self, @selector(onBack));
    [self.view addSubview:self.navBar];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    self.tableView.backgroundView = nil;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    TC6LayoutClassicNavBar(self.navBar, w);
    self.tableView.frame = CGRectMake(0.0f, 44.0f, w, MAX(0.0f, h - 44.0f));
}

- (void)onBack { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[[TC6Config sharedConfig] availableRegionCodes].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"TC6RegCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
    TC6Config *cfg = [TC6Config sharedConfig];
    NSString *code = [[cfg availableRegionCodes] objectAtIndex:(NSUInteger)indexPath.row];
    NSString *name = [[cfg availableRegionNames] objectAtIndex:(NSUInteger)indexPath.row];
    cell.textLabel.text = name;
    cell.accessoryType = [cfg.regionCode isEqualToString:code] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    TC6Config *cfg = [TC6Config sharedConfig];
    cfg.regionCode = [[cfg availableRegionCodes] objectAtIndex:(NSUInteger)indexPath.row];
    cfg.regionDisplayName = [[cfg availableRegionNames] objectAtIndex:(NSUInteger)indexPath.row];
    [cfg save];
    [tableView reloadData];
    if (self.onRegionChanged) self.onRegionChanged();
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

// ============================================================================
// TAB 2: Discover (Exact Screenshot 2 — Classic Blue Bar + Silver Search + Recent/Trending!)
// ============================================================================
@interface TC6DiscoverViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UIImageView *navBar;
@property (nonatomic, strong) UIImageView *searchBarBg;
@property (nonatomic, strong) UIView *searchPill;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) NSArray *trendingTags;
@property (nonatomic, strong) NSArray *userResults;
@property (nonatomic, assign) BOOL showingUserResults;
@property (nonatomic, copy) void (^onJumpToFeed)(void);
@end

@implementation TC6DiscoverViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.trendingTags = [NSArray arrayWithObjects:
        @"#fyp", @"#funny", @"#gaming", @"#minecraft", @"#cats", @"#vietnam", @"#nhac", @"#xuhuong", nil];
    self.userResults = [NSArray array];

    self.navBar = TC6MakeClassicBlueNavBar(@"Discover", NULL, nil, NULL);
    [self.view addSubview:self.navBar];

    self.searchBarBg = [[UIImageView alloc] initWithImage:TC6GlossySilverBarImage(44.0f)];
    self.searchBarBg.userInteractionEnabled = YES;
    [self.view addSubview:self.searchBarBg];

    self.searchPill = [[UIView alloc] initWithFrame:CGRectZero];
    self.searchPill.backgroundColor = [UIColor whiteColor];
    self.searchPill.layer.cornerRadius = 15.0f;
    self.searchPill.layer.borderWidth = 1.0f;
    self.searchPill.layer.borderColor = [UIColor colorWithRed:0.52f green:0.58f blue:0.65f alpha:1.0f].CGColor;
    [self.searchBarBg addSubview:self.searchPill];

    UIImageView *mag = [[UIImageView alloc] initWithImage:TC6DrawGlyph(TC6GlyphSearch, 15.0f, [UIColor colorWithWhite:0.55f alpha:1.0f])];
    mag.frame = CGRectMake(10.0f, 7.5f, 15.0f, 15.0f);
    [self.searchPill addSubview:mag];

    self.searchField = [[UITextField alloc] initWithFrame:CGRectZero];
    self.searchField.delegate = self;
    self.searchField.font = [UIFont systemFontOfSize:14.0f];
    self.searchField.textColor = [UIColor blackColor];
    self.searchField.placeholder = @"Keyword, #hashtag or @creator";
    self.searchField.returnKeyType = UIReturnKeySearch;
    self.searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    [self.searchField addTarget:self action:@selector(onSearchTextEdited) forControlEvents:UIControlEventEditingChanged];
    [self.searchPill addSubview:self.searchField];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 56.0f;
    [self.view addSubview:self.tableView];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.spinner.hidesWhenStopped = YES;
    [self.view addSubview:self.spinner];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onStoreChanged)
                                                 name:TC6FavoritesDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    TC6LayoutClassicNavBar(self.navBar, w);
    self.searchBarBg.frame = CGRectMake(0.0f, 44.0f, w, 44.0f);
    self.searchPill.frame = CGRectMake(8.0f, 7.0f, w - 16.0f, 30.0f);
    self.searchField.frame = CGRectMake(30.0f, 1.0f, self.searchPill.bounds.size.width - 36.0f, 28.0f);
    self.tableView.frame = CGRectMake(0.0f, 88.0f, w, MAX(0.0f, h - 88.0f));
    self.spinner.center = CGPointMake(w * 0.5f, 88.0f + (h - 88.0f) * 0.35f);
}

- (void)onStoreChanged {
    if (!self.showingUserResults) [self.tableView reloadData];
}

- (void)onSearchTextEdited {
    if (self.searchField.text.length == 0) {
        self.showingUserResults = NO;
        self.userResults = [NSArray array];
        [self.spinner stopAnimating];
        [self.tableView reloadData];
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self runSearch:textField.text];
    return YES;
}

- (void)runSearch:(NSString *)q {
    NSString *trimmed = [q stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;
    [self.searchField resignFirstResponder];
    [[TC6Store sharedStore] addRecentSearch:trimmed];

    self.showingUserResults = YES;
    self.userResults = [NSArray array];
    [self.tableView reloadData];
    [self.spinner startAnimating];

    __weak TC6DiscoverViewController *weakSelf = self;
    [[TC6TikTokAPI sharedAPI] searchUsersWithKeyword:trimmed completion:^(NSArray *users, NSString *errMsg) {
        TC6DiscoverViewController *strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf.spinner stopAnimating];
        strongSelf.userResults = users ? users : [NSArray array];
        [strongSelf.tableView reloadData];
    }];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (self.showingUserResults) return 1;
    return ([[TC6Store sharedStore] recentSearches].count > 0) ? 2 : 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.showingUserResults) return (NSInteger)self.userResults.count;
    NSArray *rec = [[TC6Store sharedStore] recentSearches];
    if (rec.count > 0 && section == 0) return (NSInteger)rec.count;
    return (NSInteger)self.trendingTags.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 24.0f;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIImageView *bg = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, tableView.bounds.size.width, 24.0f)];
    bg.image = TC6GlossySilverBarImage(24.0f);
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(12.0f, 1.0f, tableView.bounds.size.width - 24.0f, 22.0f)];
    l.font = [UIFont boldSystemFontOfSize:16.0f];
    l.textColor = [UIColor whiteColor];
    l.shadowColor = [UIColor colorWithWhite:0.0f alpha:0.45f];
    l.shadowOffset = CGSizeMake(0.0f, 1.0f);
    l.backgroundColor = [UIColor clearColor];
    if (self.showingUserResults) {
        l.text = @"Creators";
    } else {
        NSArray *rec = [[TC6Store sharedStore] recentSearches];
        l.text = (rec.count > 0 && section == 0) ? @"Recent" : @"Trending";
    }
    [bg addSubview:l];
    return bg;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"TC6DiscCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.font = [UIFont boldSystemFontOfSize:16.0f];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:13.0f];
        cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.45f alpha:1.0f];
    }
    cell.imageView.image = nil;

    if (self.showingUserResults) {
        TC6UserResult *u = [self.userResults objectAtIndex:(NSUInteger)indexPath.row];
        cell.textLabel.text = [NSString stringWithFormat:@"@%@", u.uniqueId];
        cell.detailTextLabel.text = u.followerCount > 0
            ? [NSString stringWithFormat:@"%@ \u2022 %@ followers", u.nickname, TC6FormatCount(u.followerCount)]
            : u.nickname;
        UIImage *av = [[TC6ImageCache sharedCache] cachedImageForURL:u.avatarURL];
        cell.imageView.image = av ? av : TC6FallbackAvatarImage(u.uniqueId, 38.0f);
        if (!av && u.avatarURL.length > 0) {
            [[TC6ImageCache sharedCache] loadImageForURL:u.avatarURL completion:^(UIImage *img) {
                if (img) [tableView reloadData];
            }];
        }
        return cell;
    }

    NSArray *rec = [[TC6Store sharedStore] recentSearches];
    if (rec.count > 0 && indexPath.section == 0) {
        NSString *q = [rec objectAtIndex:(NSUInteger)indexPath.row];
        cell.textLabel.text = q;
        cell.detailTextLabel.text = [q hasPrefix:@"#"] ? @"Hashtag" : ([q hasPrefix:@"@"] ? @"Creator" : @"Recent search");
    } else {
        cell.textLabel.text = [self.trendingTags objectAtIndex:(NSUInteger)indexPath.row];
        cell.detailTextLabel.text = @"Trending hashtag";
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.showingUserResults) {
        TC6UserResult *u = [self.userResults objectAtIndex:(NSUInteger)indexPath.row];
        [self.spinner startAnimating];
        __weak TC6DiscoverViewController *weakSelf = self;
        [[TC6TikTokAPI sharedAPI] fetchUserProfile:u.uniqueId completion:^(TC6UserResult *full, NSArray *videos, NSString *errMsg) {
            [weakSelf.spinner stopAnimating];
            TC6UserResult *show = full ? full : u;
            NSString *msg = [NSString stringWithFormat:@"%@\n@%@\n\nFollowers: %@\nLikes: %@\nVideos: %ld",
                             show.nickname, show.uniqueId,
                             TC6FormatCount(show.followerCount),
                             TC6FormatCount(show.heartCount),
                             (long)show.videoCount];
            UIAlertView *al = [[UIAlertView alloc] initWithTitle:@"TikTok Profile"
                                                         message:msg
                                                        delegate:nil
                                               cancelButtonTitle:@"OK"
                                               otherButtonTitles:nil];
            [al show];
        }];
        return;
    }

    NSArray *rec = [[TC6Store sharedStore] recentSearches];
    NSString *chosen = nil;
    if (rec.count > 0 && indexPath.section == 0) {
        chosen = [rec objectAtIndex:(NSUInteger)indexPath.row];
    } else {
        chosen = [self.trendingTags objectAtIndex:(NSUInteger)indexPath.row];
    }
    self.searchField.text = chosen;
    [self runSearch:chosen];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    [self.searchField resignFirstResponder];
}

@end

// ============================================================================
// TAB 3: Inbox (Classic iOS 6 Pinstripe Account Status)
// ============================================================================
@interface TC6InboxViewController : UIViewController
@property (nonatomic, strong) UIImageView *navBar;
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UILabel *titleLbl;
@property (nonatomic, strong) UILabel *descLbl;
@property (nonatomic, strong) UIButton *signInBtn;
@property (nonatomic, copy) void (^onTapSignIn)(void);
@end

@implementation TC6InboxViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = TC6PinstripeBackgroundColor();
    self.navBar = TC6MakeClassicBlueNavBar(@"Inbox", NULL, nil, NULL);
    [self.view addSubview:self.navBar];

    self.card = [[UIView alloc] initWithFrame:CGRectZero];
    self.card.backgroundColor = [UIColor whiteColor];
    self.card.layer.cornerRadius = 10.0f;
    self.card.layer.borderWidth = 1.0f;
    self.card.layer.borderColor = [UIColor colorWithWhite:0.68f alpha:1.0f].CGColor;
    [self.view addSubview:self.card];

    self.titleLbl = [[UILabel alloc] initWithFrame:CGRectZero];
    self.titleLbl.font = [UIFont boldSystemFontOfSize:16.0f];
    self.titleLbl.textColor = [UIColor blackColor];
    self.titleLbl.textAlignment = NSTextAlignmentCenter;
    self.titleLbl.backgroundColor = [UIColor clearColor];
    [self.card addSubview:self.titleLbl];

    self.descLbl = [[UILabel alloc] initWithFrame:CGRectZero];
    self.descLbl.font = [UIFont systemFontOfSize:13.0f];
    self.descLbl.textColor = [UIColor colorWithWhite:0.42f alpha:1.0f];
    self.descLbl.textAlignment = NSTextAlignmentCenter;
    self.descLbl.numberOfLines = 3;
    self.descLbl.backgroundColor = [UIColor clearColor];
    [self.card addSubview:self.descLbl];

    self.signInBtn = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    [self.signInBtn setTitle:@"Sign in with QR code" forState:UIControlStateNormal];
    [self.signInBtn addTarget:self action:@selector(onBtn) forControlEvents:UIControlEventTouchUpInside];
    [self.card addSubview:self.signInBtn];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshState)
                                                 name:TC6AccountDidChangeNotification object:nil];
    [self refreshState];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    TC6LayoutClassicNavBar(self.navBar, w);
    self.card.frame = CGRectMake(16.0f, 68.0f, w - 32.0f, 168.0f);
    CGFloat cw = self.card.bounds.size.width;
    self.titleLbl.frame = CGRectMake(14.0f, 20.0f, cw - 28.0f, 22.0f);
    self.descLbl.frame = CGRectMake(16.0f, 48.0f, cw - 32.0f, 54.0f);
    self.signInBtn.frame = CGRectMake(28.0f, 114.0f, cw - 56.0f, 36.0f);
}

- (void)refreshState {
    if ([[TC6Config sharedConfig] isSignedIn]) {
        self.titleLbl.text = @"Account Connected";
        self.descLbl.text = @"Ph\u00ean \u0111\u0103ng nh\u1eadp TikTok (sessionid) \u0111ang \u0111\u01b0\u1ee3c l\u01b0u trong iOS Keychain. Ch\u01b0a c\u00f3 th\u00f4ng b\u00e1o m\u1edbi.";
        [self.signInBtn setTitle:@"Manage Account / QR" forState:UIControlStateNormal];
    } else {
        self.titleLbl.text = @"Inbox";
        self.descLbl.text = @"Sign in with QR code (or sessionid) in Settings to connect your TikTok account.";
        [self.signInBtn setTitle:@"Sign in with QR code" forState:UIControlStateNormal];
    }
}

- (void)onBtn {
    if (self.onTapSignIn) self.onTapSignIn();
}

@end

// ============================================================================
// TAB 4: Favorites (Hearted Videos List)
// ============================================================================
@interface TC6FavoritesViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIImageView *navBar;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, copy) void (^onSelectFavorite)(TC6Video *video);
@end

@implementation TC6FavoritesViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    self.navBar = TC6MakeClassicBlueNavBar(@"Favorites", NULL, nil, NULL);
    [self.view addSubview:self.navBar];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 68.0f;
    [self.view addSubview:self.tableView];

    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.emptyLabel.font = [UIFont systemFontOfSize:13.5f];
    self.emptyLabel.textColor = [UIColor colorWithWhite:0.45f alpha:1.0f];
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 2;
    self.emptyLabel.text = @"Ch\u01b0a c\u00f3 video y\u00eau th\u00edch. B\u1ea5m \u2665 khi xem video!";
    self.emptyLabel.backgroundColor = [UIColor clearColor];
    [self.view addSubview:self.emptyLabel];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadFavs)
                                                 name:TC6FavoritesDidChangeNotification object:nil];
    [self reloadFavs];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    TC6LayoutClassicNavBar(self.navBar, w);
    self.tableView.frame = CGRectMake(0.0f, 44.0f, w, MAX(0.0f, h - 44.0f));
    self.emptyLabel.frame = CGRectMake(20.0f, 44.0f + (h - 44.0f) * 0.40f, w - 40.0f, 36.0f);
}

- (void)reloadFavs {
    NSArray *favs = [[TC6Store sharedStore] favoriteVideos];
    self.emptyLabel.hidden = (favs.count > 0);
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[[TC6Store sharedStore] favoriteVideos].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"TC6FavCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        cell.textLabel.font = [UIFont boldSystemFontOfSize:14.0f];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:12.0f];
        cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.45f alpha:1.0f];
    }
    TC6Video *v = [[[TC6Store sharedStore] favoriteVideos] objectAtIndex:(NSUInteger)indexPath.row];
    cell.textLabel.text = v.title.length > 0 ? v.title : [NSString stringWithFormat:@"@%@", v.authorUniqueId];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"@%@ \u2022 \u2665 %@", v.authorUniqueId, TC6FormatCount(v.likeCount)];
    UIImage *cov = [[TC6ImageCache sharedCache] cachedImageForURL:v.coverURL];
    cell.imageView.image = cov ? cov : TC6FallbackAvatarImage(v.authorUniqueId, 44.0f);
    if (!cov && v.coverURL.length > 0) {
        [[TC6ImageCache sharedCache] loadImageForURL:v.coverURL completion:^(UIImage *img) {
            if (img) [tableView reloadData];
        }];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    TC6Video *v = [[[TC6Store sharedStore] favoriteVideos] objectAtIndex:(NSUInteger)indexPath.row];
    if (self.onSelectFavorite) self.onSelectFavorite(v);
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath { return YES; }

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        TC6Video *v = [[[TC6Store sharedStore] favoriteVideos] objectAtIndex:(NSUInteger)indexPath.row];
        [[TC6Store sharedStore] toggleFavoriteVideo:v];
    }
}

@end

// ============================================================================
// TAB 5: Settings (Exact Screenshot 3 — Classic iOS 6 Pinstripe Grouped Table!)
// ============================================================================
@interface TC6SettingsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIImageView *navBar;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, copy) void (^onRegionDidChange)(void);
@end

@implementation TC6SettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = TC6PinstripeBackgroundColor();
    self.navBar = TC6MakeClassicBlueNavBar(@"Settings", NULL, nil, NULL);
    [self.view addSubview:self.navBar];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    self.tableView.backgroundView = nil;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onReload)
                                                 name:TC6AccountDidChangeNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)onReload { [self.tableView reloadData]; }

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    TC6LayoutClassicNavBar(self.navBar, w);
    self.tableView.frame = CGRectMake(0.0f, 44.0f, w, MAX(0.0f, h - 44.0f));
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (section == 0) ? 1 : 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return (section == 0) ? @"TikTok Account" : @"TikTok Feed";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return @"Sign in with QR code (or sessionid stored in iOS Keychain) to view your profile and personalize your feed.";
    }
    return @"TikTok v1.0.6 \u2022 Pluvia repo";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"TC6SetCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:cid];
    }
    TC6Config *cfg = [TC6Config sharedConfig];
    cell.textLabel.font = [UIFont boldSystemFontOfSize:16.0f];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:15.0f];
    cell.detailTextLabel.textColor = [UIColor colorWithRed:0.22f green:0.33f blue:0.53f alpha:1.0f];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

    if (indexPath.section == 0) {
        cell.textLabel.text = @"Sign in";
        cell.detailTextLabel.text = [cfg isSignedIn] ? cfg.signedInUsername : @"Signed out";
    } else {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Feed region";
            cell.detailTextLabel.text = cfg.regionDisplayName;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Language";
            cell.detailTextLabel.text = cfg.languageLabel;
            cell.accessoryType = UITableViewCellAccessoryNone;
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"Source";
            cell.detailTextLabel.text = [cfg feedSourceDisplayName];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"Pipeline test";
            cell.detailTextLabel.text = @"";
        }
    }
    return cell;
}

- (void)presentQRSignIn {
    TC6QRLoginViewController *qr = [[TC6QRLoginViewController alloc] init];
    [self presentViewController:qr animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        [self presentQRSignIn];
    } else if (indexPath.row == 0) {
        TC6RegionPickerController *rp = [[TC6RegionPickerController alloc] init];
        __weak TC6SettingsViewController *weakSelf = self;
        rp.onRegionChanged = ^{
            [weakSelf.tableView reloadData];
            if (weakSelf.onRegionDidChange) weakSelf.onRegionDidChange();
        };
        [self presentViewController:rp animated:YES completion:nil];
    } else if (indexPath.row == 2) {
        TC6Config *cfg = [TC6Config sharedConfig];
        cfg.feedSourceMode = (cfg.feedSourceMode + 1) % 3;
        [cfg save];
        [tableView reloadData];
        if (self.onRegionDidChange) self.onRegionDidChange();
    } else if (indexPath.row == 3) {
        UIAlertView *loading = [[UIAlertView alloc] initWithTitle:@"Pipeline test"
                                                          message:@"Running mbedTLS + WebP + MP4 Cache check..."
                                                         delegate:nil
                                                cancelButtonTitle:nil
                                                otherButtonTitles:nil];
        [loading show];
        [[TC6TikTokAPI sharedAPI] runPipelineTestWithCompletion:^(NSString *report) {
            [loading dismissWithClickedButtonIndex:0 animated:NO];
            UIAlertView *res = [[UIAlertView alloc] initWithTitle:@"Pipeline test"
                                                          message:report
                                                         delegate:nil
                                                cancelButtonTitle:@"OK"
                                                otherButtonTitles:nil];
            [res show];
        }];
    }
}

@end

// ============================================================================
// Root Container with Classic iOS 6 Glossy 5-Tab Bar (Exact Screenshots 1-3!)
// ============================================================================
@interface TC6RootViewController : UIViewController <TC6FeedDelegate>
@property (nonatomic, strong) UIView *contentWrap;
@property (nonatomic, strong) TC6FeedViewController *feedVC;
@property (nonatomic, strong) TC6DiscoverViewController *discoverVC;
@property (nonatomic, strong) TC6InboxViewController *inboxVC;
@property (nonatomic, strong) TC6FavoritesViewController *favoritesVC;
@property (nonatomic, strong) TC6SettingsViewController *settingsVC;
@property (nonatomic, strong) NSArray *tabVCs;
@property (nonatomic, assign) NSInteger activeTabIndex;

@property (nonatomic, strong) UIImageView *tabBarBg;
@property (nonatomic, strong) NSMutableArray *tabButtons;
@end

@implementation TC6RootViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];

    self.contentWrap = [[UIView alloc] initWithFrame:self.view.bounds];
    [self.view addSubview:self.contentWrap];

    self.feedVC = [[TC6FeedViewController alloc] init];
    self.feedVC.delegate = self;
    self.discoverVC = [[TC6DiscoverViewController alloc] init];
    self.inboxVC = [[TC6InboxViewController alloc] init];
    self.favoritesVC = [[TC6FavoritesViewController alloc] init];
    self.settingsVC = [[TC6SettingsViewController alloc] init];

    __weak TC6RootViewController *weakSelf = self;
    self.inboxVC.onTapSignIn = ^{
        [weakSelf selectTabIndex:4];
        [weakSelf.settingsVC presentQRSignIn];
    };
    self.favoritesVC.onSelectFavorite = ^(TC6Video *v) {
        [weakSelf selectTabIndex:0];
        [weakSelf.feedVC playSingleVideoModal:v];
    };
    self.settingsVC.onRegionDidChange = ^{
        [weakSelf.feedVC reloadFeedForCurrentSettings];
    };

    self.tabVCs = [NSArray arrayWithObjects:self.feedVC, self.discoverVC, self.inboxVC, self.favoritesVC, self.settingsVC, nil];
    for (UIViewController *vc in self.tabVCs) {
        [self addChildViewController:vc];
        vc.view.hidden = YES;
        [self.contentWrap addSubview:vc.view];
        [vc didMoveToParentViewController:self];
    }

    [self buildClassicTabBar];
    self.activeTabIndex = -1;
    [self selectTabIndex:0];
}

- (void)buildClassicTabBar {
    self.tabBarBg = [[UIImageView alloc] initWithImage:TC6GlossyBlackBarImage(49.0f)];
    self.tabBarBg.userInteractionEnabled = YES;
    [self.view addSubview:self.tabBarBg];

    NSArray *titles = [NSArray arrayWithObjects:@"For You", @"Discover", @"Inbox", @"Favorites", @"Settings", nil];
    self.tabButtons = [NSMutableArray array];
    for (NSUInteger i = 0; i < 5; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = (NSInteger)i;
        [b addTarget:self action:@selector(onTabTapped:) forControlEvents:UIControlEventTouchUpInside];

        UIView *hiPill = [[UIView alloc] initWithFrame:CGRectZero];
        hiPill.tag = 200;
        hiPill.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.13f];
        hiPill.layer.cornerRadius = 4.0f;
        hiPill.userInteractionEnabled = NO;
        hiPill.hidden = YES;
        [b addSubview:hiPill];

        UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
        iv.tag = 201;
        iv.contentMode = UIViewContentModeCenter;
        iv.userInteractionEnabled = NO;
        [b addSubview:iv];

        UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectZero];
        lbl.tag = 202;
        lbl.font = [UIFont boldSystemFontOfSize:10.0f];
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.text = [titles objectAtIndex:i];
        lbl.backgroundColor = [UIColor clearColor];
        lbl.userInteractionEnabled = NO;
        [b addSubview:lbl];

        [self.tabBarBg addSubview:b];
        [self.tabButtons addObject:b];
    }
}

- (void)updateTabVisuals {
    static const TC6TabIcon sIcons[5] = {
        TC6TabIconForYou, TC6TabIconDiscover, TC6TabIconInbox, TC6TabIconFavorites, TC6TabIconSettings
    };
    for (NSUInteger i = 0; i < self.tabButtons.count; i++) {
        UIButton *b = [self.tabButtons objectAtIndex:i];
        BOOL sel = ((NSInteger)i == self.activeTabIndex);
        UIView *pill = [b viewWithTag:200];
        UIImageView *iv = (UIImageView *)[b viewWithTag:201];
        UILabel *lbl = (UILabel *)[b viewWithTag:202];
        pill.hidden = !sel;
        iv.image = TC6DrawTabIcon(sIcons[i], 26.0f, sel);
        lbl.textColor = sel ? [UIColor whiteColor] : [UIColor colorWithWhite:0.58f alpha:1.0f];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat tabH = 49.0f;

    self.contentWrap.frame = CGRectMake(0.0f, 0.0f, w, MAX(0.0f, h - tabH));
    for (UIViewController *vc in self.tabVCs) {
        vc.view.frame = self.contentWrap.bounds;
    }

    self.tabBarBg.frame = CGRectMake(0.0f, h - tabH, w, tabH);
    CGFloat bw = floorf(w / 5.0f);
    for (NSUInteger i = 0; i < self.tabButtons.count; i++) {
        UIButton *b = [self.tabButtons objectAtIndex:i];
        CGFloat thisW = (i == 4) ? (w - bw * 4.0f) : bw;
        b.frame = CGRectMake((CGFloat)i * bw, 0.0f, thisW, tabH);
        [b viewWithTag:200].frame = CGRectMake(2.0f, 2.0f, thisW - 4.0f, tabH - 4.0f);
        [b viewWithTag:201].frame = CGRectMake(0.0f, 4.0f, thisW, 28.0f);
        [b viewWithTag:202].frame = CGRectMake(0.0f, 34.0f, thisW, 12.0f);
    }
}

- (void)selectTabIndex:(NSInteger)idx {
    if (idx < 0 || idx >= (NSInteger)self.tabVCs.count) return;
    if (self.activeTabIndex == idx) return;
    self.activeTabIndex = idx;
    for (NSUInteger i = 0; i < self.tabVCs.count; i++) {
        UIViewController *vc = [self.tabVCs objectAtIndex:i];
        vc.view.hidden = ((NSInteger)i != idx);
    }
    if (idx == 0) [self.feedVC resumePlaybackIfActive];
    else [self.feedVC pausePlayback];
    [self updateTabVisuals];
}

- (void)onTabTapped:(UIButton *)btn {
    [self selectTabIndex:btn.tag];
}

- (void)feedDidTapSearchButton {
    [self selectTabIndex:1];
}

- (BOOL)shouldAutorotate { return NO; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }

@end

// ============================================================================
// TC6AppDelegate
// ============================================================================
@implementation TC6AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
    [[TC6VideoCache sharedCache] prepareCacheDirectory];
    [application setStatusBarStyle:UIStatusBarStyleBlackOpaque animated:NO];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [UIColor blackColor];
    self.rootVC = [[TC6RootViewController alloc] init];
    self.window.rootViewController = self.rootVC;
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    [self.rootVC.feedVC pausePlayback];
}

- (void)applicationWillEnterForeground:(UIApplication *)application {
    if (self.rootVC.activeTabIndex == 0) {
        [self.rootVC.feedVC resumePlaybackIfActive];
    }
}

@end

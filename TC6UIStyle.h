#import <UIKit/UIKit.h>

typedef enum {
    TC6TabIconForYou = 0,
    TC6TabIconDiscover,
    TC6TabIconInbox,
    TC6TabIconFavorites,
    TC6TabIconSettings
} TC6TabIcon;

typedef enum {
    TC6GlyphSearch = 0,
    TC6GlyphRefresh,
    TC6GlyphSoundOn,
    TC6GlyphSoundOff,
    TC6GlyphHeart,
    TC6GlyphComment,
    TC6GlyphShare,
    TC6GlyphPlay
} TC6Glyph;

// Classic iOS 6 glossy bars & pinstripe backgrounds
UIImage *TC6GlossyBlackBarImage(CGFloat height);
UIImage *TC6GlossyBlueBarImage(CGFloat height);
UIImage *TC6GlossySilverBarImage(CGFloat height);
UIImage *TC6GlossyDarkButtonImage(CGSize size, BOOL highlighted);
UIImage *TC6GlossyCircleButtonImage(CGFloat diameter);
UIColor *TC6PinstripeBackgroundColor(void);

// Classic iOS 6 tab icons (glowing blue gradient when active, embossed gray when inactive)
UIImage *TC6DrawTabIcon(TC6TabIcon icon, CGFloat size, BOOL selected);
UIImage *TC6DrawGlyph(TC6Glyph glyph, CGFloat size, UIColor *color);
UIImage *TC6FallbackAvatarImage(NSString *name, CGFloat size);

NSString *TC6FormatCount(double count);

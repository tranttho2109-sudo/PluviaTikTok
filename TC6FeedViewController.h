#import <UIKit/UIKit.h>
#import "TC6Model.h"

@protocol TC6FeedDelegate <NSObject>
@optional
- (void)feedDidTapSearchButton;
- (void)feedDidTapCreatorUniqueId:(NSString *)uniqueId fallbackNickname:(NSString *)nickname fallbackAvatarURL:(NSString *)avatarURL;
@end

@interface TC6FeedViewController : UIViewController
@property (nonatomic, weak) id<TC6FeedDelegate> delegate;
- (void)reloadFeedForCurrentSettings;
- (void)applyVideoFitModeFromConfig;
- (void)pausePlayback;
- (void)resumePlaybackIfActive;
- (void)playSingleVideoModal:(TC6Video *)video;
@end

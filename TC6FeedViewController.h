#import <UIKit/UIKit.h>
#import "TC6Model.h"

@protocol TC6FeedDelegate <NSObject>
@optional
- (void)feedDidTapSearchButton;
- (void)feedDidRequestSignIn;
- (void)feedDidTapCreatorUniqueId:(NSString *)uniqueId fallbackNickname:(NSString *)nickname fallbackAvatarURL:(NSString *)avatarURL;
@end

@interface TC6FeedViewController : UIViewController
@property (nonatomic, weak) id<TC6FeedDelegate> delegate;
- (id)initModalWithVideos:(NSArray *)videos
               startIndex:(NSInteger)startIndex
                    title:(NSString *)title
                onDismiss:(void (^)(void))onDismiss;
- (void)reloadFeedForCurrentSettings;
- (void)applyVideoFitModeFromConfig;
- (void)pausePlayback;
- (void)resumePlaybackIfActive;
- (void)playSingleVideoModal:(TC6Video *)video;
@end

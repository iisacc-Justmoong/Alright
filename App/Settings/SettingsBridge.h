#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Makes the existing owner-thread settings model available to SwiftUI.
@interface AlrightSettingsBridge : NSObject

/// The currently observed state of the login starter.
@property(nonatomic, readonly) BOOL launchAtLogin;

/// Receives each state transition, including a deferred rejection rollback.
@property(nonatomic, copy, nullable) void (^changeHandler)(BOOL enabled);

/// Requests a new state through the existing Service Management adapter.
- (void)changeLaunchAtLogin:(BOOL)enabled NS_SWIFT_NAME(changeLaunchAtLogin(_:));

@end

/// Exposes the existing noninteractive service commands to the Swift entry point.
@interface AlrightServiceControlBridge : NSObject

/// Identifies supported commands before SwiftUI is initialized.
+ (BOOL)recognizes:(NSString *)command NS_SWIFT_NAME(recognizes(_:));

/// Runs a supported command and returns its existing process exit status.
+ (int)run:(NSString *)command NS_SWIFT_NAME(run(_:));

@end

NS_ASSUME_NONNULL_END

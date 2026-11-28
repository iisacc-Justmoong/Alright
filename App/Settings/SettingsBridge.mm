#import "SettingsBridgeNative.h"
#include "ServiceControl.h"
#include <memory>
#include <utility>

@implementation AlrightSettingsBridge {
    std::unique_ptr<SettingsViewModel> _model;
    ii::core::ObservableSubscription _observation;
}

/// Uses the default macOS Service Management adapter in the app.
- (instancetype)init { return [self initWithServices:alright::makeBackgroundServices()]; }

/// Creates the existing model and forwards its owner-thread notifications.
- (instancetype)initWithServices:(std::shared_ptr<alright::BackgroundServices>)services {
    self = [super init];
    if (self) {
        _model = std::make_unique<SettingsViewModel>(std::move(services));
        __weak AlrightSettingsBridge* weakSelf = self;
        _observation = _model->launchAtLogin.observe([weakSelf](const bool& enabled, std::uint64_t) {
            AlrightSettingsBridge* strongSelf = weakSelf;
            if (strongSelf.changeHandler) strongSelf.changeHandler(enabled);
        });
    }
    return self;
}

/// Reads the system-confirmed or currently pending value on the model's owner thread.
- (BOOL)launchAtLogin { return _model->launchAtLogin.get(); }

/// Leaves registration, error reporting, and rollback to the existing model.
- (void)changeLaunchAtLogin:(BOOL)enabled { _model->changeLaunchAtLogin(enabled); }

@end

@implementation AlrightServiceControlBridge

/// Keeps command recognition identical to the existing native CLI.
+ (BOOL)recognizes:(NSString *)command { return isServiceCommand(command.UTF8String); }

/// Executes the existing native CLI without initializing the settings model.
+ (int)run:(NSString *)command { return runServiceCommand(command.UTF8String); }

@end

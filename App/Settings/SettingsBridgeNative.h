#import "SettingsBridge.h"
#include "SettingsViewModel.h"
#include <memory>

/// Native-only injection point for replacing the Service Management adapter.
@interface AlrightSettingsBridge (NativeServices)

/// Creates the bridge with a caller-supplied settings-service implementation.
- (instancetype)initWithServices:(std::shared_ptr<alright::BackgroundServices>)services;

@end

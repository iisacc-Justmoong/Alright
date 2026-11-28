#import <Foundation/Foundation.h>
#import "SettingsBridgeNative.h"
#include <memory>
#include <stdexcept>
#include <utility>

/// Makes a failed check visible in optimized builds.
static void check(bool value) { if (!value) throw std::runtime_error("settings bridge contract failed"); }

/// Supplies an isolated Service Management adapter to the real native bridge.
class BridgeServices final : public alright::BackgroundServices {
public:
    bool enabled = false;
    bool accept = true;
    int workerRegistrations = 0;
    int loginFailures = 0;
    std::function<void()> pending;

    /// Records setup without registering a real LaunchAgent.
    bool ensureWorker() override { ++workerRegistrations; return true; }
    /// Reports the fake system's accepted state.
    bool loginEnabled() const override { return enabled; }
    /// Either commits a selection or reproduces a system rejection.
    bool setLoginEnabled(bool value) override { if (accept) enabled = value; return accept; }
    /// Records a rejected login setting without presenting an alert.
    void reportFailure() override { ++loginFailures; }
    /// The fake worker is always available.
    void reportWorkerFailure() override { throw std::runtime_error("unexpected worker failure"); }
    /// Saves the deferred rollback for explicit test delivery.
    void schedule(std::function<void()> action) override { pending = std::move(action); }
    /// Delivers one queued rollback on the model's owner thread.
    void settle() { if (pending) { auto action = std::move(pending); action(); } }
};

/// Verifies that the Swift-facing bridge delivers settings updates and rollbacks.
int main() {
    @autoreleasepool {
        auto services = std::make_shared<BridgeServices>();
        AlrightSettingsBridge* bridge = [[AlrightSettingsBridge alloc] initWithServices:services];
        NSMutableArray<NSNumber*>* events = [NSMutableArray array];
        bridge.changeHandler = ^(BOOL enabled) { [events addObject:@(enabled)]; };
        check(services->workerRegistrations == 1 && !bridge.launchAtLogin);
        [bridge changeLaunchAtLogin:YES];
        check(services->enabled && bridge.launchAtLogin);
        services->accept = false;
        [bridge changeLaunchAtLogin:NO];
        check(!bridge.launchAtLogin && services->loginFailures == 1);
        services->settle();
        check(bridge.launchAtLogin && [events isEqualToArray:@[@YES, @NO, @YES]]);
        check([AlrightServiceControlBridge recognizes:@"status"]);
        check(![AlrightServiceControlBridge recognizes:@"unknown"]);
    }
}

#import <AppKit/AppKit.h>
#import <ServiceManagement/ServiceManagement.h>
#include "SettingsViewModel.h"
#include "ServiceControl.h"

namespace {
/// Uses separate Service Management registrations for demand and login startup.
class MacBackgroundServices final : public alright::BackgroundServices {
public:
    /// Registers the Mach-service agent without overriding a pending approval.
    bool ensureWorker() override {
        SMAppService* worker = [SMAppService agentServiceWithPlistName:@"com.iisacc.Alright.worker.plist"];
        if (worker.status == SMAppServiceStatusEnabled) return true;
        if (!shouldRegisterWorker(false, worker.status == SMAppServiceStatusRequiresApproval)) return false;
        NSError* error = nil;
        if ([worker registerAndReturnError:&error]) return worker.status == SMAppServiceStatusEnabled;
        NSLog(@"Alright worker registration failed: %@", error.localizedDescription);
        return false;
    }

    /// Reports only a login agent that macOS currently considers enabled.
    bool loginEnabled() const override {
        return [SMAppService agentServiceWithPlistName:@"com.iisacc.Alright.login.plist"].status == SMAppServiceStatusEnabled;
    }

    /// Applies the separate login registration without removing the worker.
    bool setLoginEnabled(bool enabled) override {
        SMAppService* login = [SMAppService agentServiceWithPlistName:@"com.iisacc.Alright.login.plist"];
        if (enabled && login.status == SMAppServiceStatusEnabled) return true;
        if (!enabled && (login.status == SMAppServiceStatusNotRegistered || login.status == SMAppServiceStatusNotFound)) return true;
        NSError* error = nil;
        BOOL succeeded = enabled ? [login registerAndReturnError:&error] : [login unregisterAndReturnError:&error];
        if (!succeeded) NSLog(@"Alright login setting failed: %@", error.localizedDescription);
        return succeeded;
    }

    /// Directs the user to macOS when a login setting cannot be applied.
    void reportFailure() override {
        NSAlert* alert = [[NSAlert alloc] init];
        alert.messageText = @"Could not change Launch at login";
        alert.informativeText = @"Check Alright in System Settings → General → Login Items & Extensions.";
        [alert runModal];
    }

    /// Reports a missing or disallowed on-demand background service.
    void reportWorkerFailure() override {
        NSAlert* alert = [[NSAlert alloc] init];
        alert.messageText = @"Alright background service is unavailable";
        alert.informativeText = @"Allow Alright under System Settings → General → Login Items & Extensions.";
        [alert runModal];
    }

    /// Reconciles the observable after the current UI event has completed.
    void schedule(std::function<void()> action) override {
        dispatch_async(dispatch_get_main_queue(), ^{ action(); });
    }
};
}

std::shared_ptr<alright::BackgroundServices> alright::makeBackgroundServices() {
    return std::make_shared<MacBackgroundServices>();
}

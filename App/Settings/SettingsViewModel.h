#pragma once

#include <iiSDKCore/Core/Property/Observable.h>
#include <functional>
#include <memory>

namespace alright {

/// Platform boundary for the independent worker and optional login starter.
class BackgroundServices {
public:
    /// Releases the platform adapter through its abstract interface.
    virtual ~BackgroundServices() = default;
    /// Registers the on-demand worker unless it is already available.
    virtual bool ensureWorker() = 0;
    /// Reads the system-confirmed login starter state.
    virtual bool loginEnabled() const = 0;
    /// Registers or unregisters the optional login starter.
    virtual bool setLoginEnabled(bool enabled) = 0;
    /// Explains why the requested login preference could not be applied.
    virtual void reportFailure() = 0;
    /// Explains that Finder cannot reach the background worker.
    virtual void reportWorkerFailure() = 0;
    /// Defers view updates until after the current input callback.
    virtual void schedule(std::function<void()> action) = 0;
};

/// Creates the macOS Service Management adapter used by the settings view.
std::shared_ptr<BackgroundServices> makeBackgroundServices();
}

/// Owns the setting displayed by the single LVUI checkbox.
class SettingsViewModel final {
public:
    /// Binds the view model to the default operating-system adapter.
    SettingsViewModel();
    /// Allows tests and alternative platforms to provide their own adapter.
    explicit SettingsViewModel(std::shared_ptr<alright::BackgroundServices> services);
    /// Invalidates callbacks that might still be queued by the adapter.
    ~SettingsViewModel();

    /// The system-confirmed login preference, observed by the generated view.
    ii::core::Observable<bool> launchAtLogin{false};

    /// Applies a user choice while retaining on-demand worker registration.
    void changeLaunchAtLogin(bool enabled);

private:
    std::shared_ptr<alright::BackgroundServices> services_;
    std::shared_ptr<int> lifetime_ = std::make_shared<int>(0);
};

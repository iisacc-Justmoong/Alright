#include "SettingsViewModel.h"
#include <stdexcept>
#include <utility>

SettingsViewModel::SettingsViewModel()
    : SettingsViewModel(alright::makeBackgroundServices()) {}

SettingsViewModel::SettingsViewModel(std::shared_ptr<alright::BackgroundServices> services)
    : services_(std::move(services)) {
    if (!services_) throw std::invalid_argument("Background services are required");
    if (!services_->ensureWorker()) {
        std::weak_ptr<int> lifetime = lifetime_;
        auto services = services_;
        services_->schedule([services, lifetime] {
            if (lifetime.lock()) services->reportWorkerFailure();
        });
    }
    launchAtLogin.set(services_->loginEnabled());
}

SettingsViewModel::~SettingsViewModel() { lifetime_.reset(); }

void SettingsViewModel::changeLaunchAtLogin(bool enabled) {
    launchAtLogin.set(enabled);
    const bool changed = services_->setLoginEnabled(enabled);
    const bool actual = services_->loginEnabled();
    if (changed && actual == enabled) return;
    services_->reportFailure();
    std::weak_ptr<int> lifetime = lifetime_;
    // Reconcile after the input callback so the view observes rejected selections.
    services_->schedule([this, lifetime, actual] {
        if (lifetime.lock()) launchAtLogin.set(actual);
    });
}

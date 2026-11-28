#include "SettingsViewModel.h"
#include "ServiceControl.h"
#include <memory>
#include <stdexcept>
#include <utility>
#include <vector>

/// Keeps checks active in Release builds as well as Debug builds.
static void check(bool value) { if (!value) throw std::runtime_error("settings contract failed"); }

/// A replaceable service exercises the settings contract without changing login items.
class FakeBackgroundServices final : public alright::BackgroundServices {
public:
    bool enabled = false;
    bool accept = true;
    bool workerAvailable = true;
    int workerRegistrations = 0;
    int loginChanges = 0;
    int workerFailures = 0;

    bool ensureWorker() override { ++workerRegistrations; return workerAvailable; }
    bool loginEnabled() const override { return enabled; }
    bool setLoginEnabled(bool value) override {
        ++loginChanges;
        if (accept) enabled = value;
        return accept;
    }
    void reportFailure() override {}
    void reportWorkerFailure() override { ++workerFailures; }
    void schedule(std::function<void()> action) override { pending = std::move(action); }
    void settle() { if (pending) { auto action = std::move(pending); action(); } }

private:
    std::function<void()> pending;
};

int main() {
    check(isServiceCommand("status") && isServiceCommand("register-worker") && isServiceCommand("unregister-worker"));
    check(isServiceCommand("enable-login") && isServiceCommand("disable-login") && !isServiceCommand("unknown"));
    check(shouldRegisterWorker(false, false));
    check(!shouldRegisterWorker(true, false) && !shouldRegisterWorker(false, true));
    auto services = std::make_shared<FakeBackgroundServices>();
    SettingsViewModel model(services);
    check(services->workerRegistrations == 1 && !model.launchAtLogin.get());
    model.changeLaunchAtLogin(true);
    check(services->enabled && model.launchAtLogin.get());
    model.changeLaunchAtLogin(false);
    check(!services->enabled && !model.launchAtLogin.get());
    check(services->workerRegistrations == 1 && services->loginChanges == 2);
    std::vector<bool> observed;
    auto subscription = model.launchAtLogin.observe([&observed](const bool& value, std::uint64_t) {
        observed.push_back(value);
    });
    services->accept = false;
    model.changeLaunchAtLogin(true);
    services->settle();
    check(!services->enabled && !model.launchAtLogin.get());
    check(observed == std::vector<bool>({true, false}));
    auto unavailable = std::make_shared<FakeBackgroundServices>();
    unavailable->workerAvailable = false;
    SettingsViewModel blocked(unavailable);
    unavailable->settle();
    check(unavailable->workerFailures == 1 && !blocked.launchAtLogin.get());
}

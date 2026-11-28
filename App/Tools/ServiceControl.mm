#import <Foundation/Foundation.h>
#import <ServiceManagement/ServiceManagement.h>
#include "ServiceControl.h"
#include <cstdio>

bool isServiceCommand(std::string_view command) {
    return command == "status" || command == "register-worker" || command == "unregister-worker"
        || command == "enable-login" || command == "disable-login";
}

bool shouldRegisterWorker(bool enabled, bool awaitingApproval) {
    return !enabled && !awaitingApproval;
}

int runServiceCommand(std::string_view command) {
    @autoreleasepool {
        SMAppService* worker = [SMAppService agentServiceWithPlistName:@"com.iisacc.Alright.worker.plist"];
        SMAppService* login = [SMAppService agentServiceWithPlistName:@"com.iisacc.Alright.login.plist"];
        NSError* error = nil;
        BOOL success = YES;
        if (command == "register-worker") {
            if (shouldRegisterWorker(worker.status == SMAppServiceStatusEnabled,
                                     worker.status == SMAppServiceStatusRequiresApproval))
                success = [worker registerAndReturnError:&error];
            success = success && worker.status == SMAppServiceStatusEnabled;
        } else if (command == "unregister-worker") {
            if (worker.status != SMAppServiceStatusNotRegistered && worker.status != SMAppServiceStatusNotFound)
                success = [worker unregisterAndReturnError:&error];
        } else if (command == "enable-login") {
            if (login.status != SMAppServiceStatusEnabled) success = [login registerAndReturnError:&error];
            success = success && login.status == SMAppServiceStatusEnabled;
        } else if (command == "disable-login") {
            if (login.status != SMAppServiceStatusNotRegistered && login.status != SMAppServiceStatusNotFound)
                success = [login unregisterAndReturnError:&error];
        } else if (command != "status") {
            std::fprintf(stderr, "Unknown command\n");
            return 2;
        }
        std::printf("{\"workerStatus\":%ld,\"loginStatus\":%ld}\n", (long)worker.status, (long)login.status);
        if (!success && error) std::fprintf(stderr, "%s\n", error.localizedDescription.UTF8String);
        return success ? 0 : 1;
    }
}

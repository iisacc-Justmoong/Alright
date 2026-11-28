#pragma once

#include <string_view>

/// Recognizes noninteractive background-service commands accepted by Alright.
bool isServiceCommand(std::string_view command);

/// Allows a registration attempt when no enabled or approval-pending job exists.
bool shouldRegisterWorker(bool enabled, bool awaitingApproval);

/// Executes one recognized command in the actual app bundle's process identity.
int runServiceCommand(std::string_view command);

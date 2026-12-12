cmake_minimum_required(VERSION 3.31)
include(cmake/single-app/Defaults.cmake)
set(CMAKE_OSX_DEPLOYMENT_TARGET "14.0" CACHE STRING "Minimum macOS version")
project(Alright VERSION 0.6.3 LANGUAGES CXX OBJCXX Swift)
set(ALRIGHT_BUILD_NUMBER 11)

if(NOT CMAKE_SYSTEM_NAME STREQUAL "Darwin")
    message(FATAL_ERROR "Alright currently requires macOS and AppKit.")
endif()
if(NOT CMAKE_BINARY_DIR STREQUAL "${CMAKE_SOURCE_DIR}/build")
    message(FATAL_ERROR "Use the project build/ directory: cmake -S . -B build")
endif()

set(CMAKE_Swift_LANGUAGE_VERSION 6)
# Swift's Ninja driver otherwise defaults to the build host OS version.
if(CMAKE_OSX_ARCHITECTURES)
    set(ALRIGHT_ARCH "${CMAKE_OSX_ARCHITECTURES}")
else()
    set(ALRIGHT_ARCH "${CMAKE_SYSTEM_PROCESSOR}")
endif()
if(NOT ALRIGHT_ARCH MATCHES "^(arm64|x86_64)$")
    message(FATAL_ERROR "Build one macOS architecture at a time: arm64 or x86_64")
endif()
add_compile_options("$<$<COMPILE_LANGUAGE:Swift>:-target>" "$<$<COMPILE_LANGUAGE:Swift>:${ALRIGHT_ARCH}-apple-macosx${CMAKE_OSX_DEPLOYMENT_TARGET}>")
find_library(APPKIT_FRAMEWORK AppKit REQUIRED)
find_library(FINDER_SYNC_FRAMEWORK FinderSync REQUIRED)
find_library(SERVICE_MANAGEMENT_FRAMEWORK ServiceManagement REQUIRED)
find_library(SWIFTUI_FRAMEWORK SwiftUI REQUIRED)
list(PREPEND CMAKE_PREFIX_PATH "$ENV{HOME}/.local/SDK/iiSDKCore")
find_package(iiSDKCore 0.20 CONFIG REQUIRED COMPONENTS Observation)
set(ALRIGHT_SIGNING_IDENTITY "Developer ID Application: MUYEONG YUN (5U49ST9XZH)" CACHE STRING "Host and extension signing identity")
set(ALRIGHT_TEAM_ID "5U49ST9XZH" CACHE STRING "Signing identity team identifier")
option(ALRIGHT_APP_STORE "Build the sandboxed Mac App Store distribution channel" OFF)
set(ALRIGHT_INSTALLER_IDENTITY "3rd Party Mac Developer Installer: MUYEONG YUN (5U49ST9XZH)" CACHE STRING "Mac App Store installer signing identity")
set(ALRIGHT_HOST_PROVISION_PROFILE "" CACHE FILEPATH "Optional Mac App Store host provisioning profile")
set(ALRIGHT_EXTENSION_PROVISION_PROFILE "" CACHE FILEPATH "Optional Mac App Store Finder Sync provisioning profile")
if(ALRIGHT_HOST_PROVISION_PROFILE OR ALRIGHT_EXTENSION_PROVISION_PROFILE)
    if(NOT ALRIGHT_APP_STORE)
        message(FATAL_ERROR "Provisioning profiles require ALRIGHT_APP_STORE=ON")
    endif()
    if(NOT ALRIGHT_HOST_PROVISION_PROFILE OR NOT ALRIGHT_EXTENSION_PROVISION_PROFILE)
        message(FATAL_ERROR "Set both ALRIGHT_HOST_PROVISION_PROFILE and ALRIGHT_EXTENSION_PROVISION_PROFILE")
    endif()
    foreach(profile IN ITEMS ALRIGHT_HOST_PROVISION_PROFILE ALRIGHT_EXTENSION_PROVISION_PROFILE)
        get_filename_component(${profile} "${${profile}}" ABSOLUTE BASE_DIR "${CMAKE_SOURCE_DIR}")
        if(NOT EXISTS "${${profile}}" OR IS_DIRECTORY "${${profile}}")
            message(FATAL_ERROR "${profile} must name an existing provisioning profile file")
        endif()
    endforeach()
endif()
if(ALRIGHT_APP_STORE)
    if(NOT ALRIGHT_SIGNING_IDENTITY MATCHES "^(Apple Distribution|3rd Party Mac Developer Application):")
        message(FATAL_ERROR "App Store builds require ALRIGHT_SIGNING_IDENTITY to name an Apple Distribution or Mac App Distribution certificate")
    endif()
    set(ALRIGHT_APP_STORE_SWIFT true)
    set(ALRIGHT_APP_SANDBOX_ENTITLEMENT "<key>com.apple.security.app-sandbox</key><true/>")
    set(ALRIGHT_SIGNING_TIMESTAMP --timestamp)
else()
    set(ALRIGHT_APP_STORE_SWIFT false)
    set(ALRIGHT_APP_SANDBOX_ENTITLEMENT "")
    set(ALRIGHT_SIGNING_TIMESTAMP --timestamp=none)
endif()
set(ALRIGHT_APP_GROUP "${ALRIGHT_TEAM_ID}.com.iisacc.Alright")
configure_file(resources/App.entitlements.in App.entitlements @ONLY)
configure_file(resources/FinderSync.entitlements.in FinderSync.entitlements @ONLY)
configure_file(App/Daemon/Helper.entitlements.in Helper.entitlements @ONLY)
configure_file(App/Daemon/DaemonInfo.plist.in generated/DaemonInfo.plist @ONLY)
set(ALRIGHT_PROFILE_COMMANDS
    COMMAND "${CMAKE_COMMAND}" -E rm -f "$<TARGET_BUNDLE_DIR:Alright>/Contents/embedded.provisionprofile"
        "$<TARGET_BUNDLE_DIR:AlrightFinderSync>/Contents/embedded.provisionprofile")
if(ALRIGHT_HOST_PROVISION_PROFILE)
    # TestFlight profiles authorize each executable's explicit application identity.
    foreach(bundle IN ITEMS App FinderSync)
        if(bundle STREQUAL "App")
            set(bundle_identifier "com.iisacc.Alright")
        else()
            set(bundle_identifier "com.iisacc.Alright.FinderSync")
        endif()
        file(READ "${CMAKE_BINARY_DIR}/${bundle}.entitlements" entitlements)
        string(REPLACE "</dict>"
            "<key>com.apple.application-identifier</key><string>${ALRIGHT_TEAM_ID}.${bundle_identifier}</string><key>com.apple.developer.team-identifier</key><string>${ALRIGHT_TEAM_ID}</string></dict>"
            entitlements "${entitlements}")
        file(WRITE "${CMAKE_BINARY_DIR}/${bundle}.entitlements" "${entitlements}")
    endforeach()
    list(APPEND ALRIGHT_PROFILE_COMMANDS
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${ALRIGHT_HOST_PROVISION_PROFILE}"
            "$<TARGET_BUNDLE_DIR:Alright>/Contents/embedded.provisionprofile"
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${ALRIGHT_EXTENSION_PROVISION_PROFILE}"
            "$<TARGET_BUNDLE_DIR:AlrightFinderSync>/Contents/embedded.provisionprofile")
endif()

configure_file(resources/BuildConfiguration.swift.in generated/BuildConfiguration.swift @ONLY)
configure_file(App/Daemon/WorkerLaunchAgent.plist.in generated/com.iisacc.Alright.worker.plist @ONLY)
configure_file(App/Daemon/LoginLaunchAgent.plist.in generated/com.iisacc.Alright.login.plist @ONLY)
find_package(iiFileProviderSwift 0.6 CONFIG REQUIRED)
set(ALRIGHT_SHARED ${iiFileProviderSwift_SOURCE} src/core/DocumentCreator.swift src/core/DocumentKind.swift src/core/CanvasSize.swift src/core/PhotoshopDocument.swift src/core/IllustratorDocument.swift src/shared/FolderStore.swift src/shared/TerminalConfiguration.swift src/shared/WorkerProtocol.swift src/shared/WorkerRequest.swift "${CMAKE_BINARY_DIR}/generated/BuildConfiguration.swift")
set(ALRIGHT_DOCUMENT_SERVICE src/app/DocumentService.swift src/app/FinderRenamer.swift)
add_executable(AlrightFinderSync MACOSX_BUNDLE ${ALRIGHT_SHARED} src/finder_extension/FinderSync.swift src/finder_extension/main.swift)
target_link_libraries(AlrightFinderSync PRIVATE "${APPKIT_FRAMEWORK}" "${FINDER_SYNC_FRAMEWORK}")
set_target_properties(AlrightFinderSync PROPERTIES
    BUNDLE_EXTENSION appex
    XCODE_PRODUCT_TYPE "com.apple.product-type.app-extension"
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/resources/FinderSync-Info.plist.in"
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/build/bin/Alright.app/Contents/PlugIns$<0:>"
    XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED NO
    XCODE_ATTRIBUTE_SKIP_INSTALL YES)

add_executable(AlrightDaemon ${ALRIGHT_SHARED} ${ALRIGHT_DOCUMENT_SERVICE} App/Daemon/DocumentWorker.swift App/Daemon/TerminalService.swift App/Daemon/main.swift)
target_compile_options(AlrightDaemon PRIVATE -parse-as-library)
target_link_options(AlrightDaemon PRIVATE "SHELL:-Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker '${CMAKE_BINARY_DIR}/generated/DaemonInfo.plist'")
set_property(TARGET AlrightDaemon APPEND PROPERTY LINK_DEPENDS "${CMAKE_BINARY_DIR}/generated/DaemonInfo.plist")
target_link_libraries(AlrightDaemon PRIVATE "${APPKIT_FRAMEWORK}")
set_target_properties(AlrightDaemon PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/build/bin/Alright.app/Contents/MacOS$<0:>")

add_executable(AlrightIconGenerator tools/GenerateIcon.swift)
target_compile_options(AlrightIconGenerator PRIVATE -parse-as-library)
target_link_libraries(AlrightIconGenerator PRIVATE "${APPKIT_FRAMEWORK}")
set(ALRIGHT_ICON "${CMAKE_BINARY_DIR}/generated/Alright.icns")
add_custom_command(OUTPUT "${ALRIGHT_ICON}"
    COMMAND AlrightIconGenerator "${CMAKE_SOURCE_DIR}/resources/AppIcon/Alright.png"
        "${CMAKE_BINARY_DIR}/generated/Alright.iconset"
    COMMAND /usr/bin/iconutil -c icns "${CMAKE_BINARY_DIR}/generated/Alright.iconset" -o "${ALRIGHT_ICON}"
    DEPENDS AlrightIconGenerator tools/GenerateIcon.swift resources/AppIcon/Alright.png VERBATIM)
set_source_files_properties("${ALRIGHT_ICON}" PROPERTIES MACOSX_PACKAGE_LOCATION Resources GENERATED TRUE)
add_library(AlrightSettingsNative STATIC App/Settings/SettingsBridge.mm App/Settings/SettingsViewModel.cpp
    App/Settings/BackgroundServicesMac.mm App/Tools/ServiceControl.mm)
target_include_directories(AlrightSettingsNative PRIVATE "${CMAKE_SOURCE_DIR}/App/Settings" "${CMAKE_SOURCE_DIR}/App/Tools")
target_compile_features(AlrightSettingsNative PRIVATE cxx_std_23)
target_compile_options(AlrightSettingsNative PRIVATE "$<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>")
target_link_libraries(AlrightSettingsNative PRIVATE iiSDKCore::Observation "${APPKIT_FRAMEWORK}" "${SERVICE_MANAGEMENT_FRAMEWORK}")
add_executable(Alright MACOSX_BUNDLE "${ALRIGHT_ICON}" ${ALRIGHT_SHARED}
    App/Settings/main.swift App/Settings/SettingsApplication.swift App/Settings/SettingsView.swift
    App/Settings/SettingsPresentationModel.swift App/Settings/NativeSettingsState.swift
    App/Settings/NativeTerminalSelection.swift App/Tools/TerminalCLI.swift)
target_compile_options(Alright PRIVATE -parse-as-library -import-objc-header "${CMAKE_SOURCE_DIR}/App/Settings/SettingsBridge.h")
target_link_libraries(Alright PRIVATE AlrightSettingsNative iiSDKCore::Observation "${APPKIT_FRAMEWORK}"
    "${SWIFTUI_FRAMEWORK}" "${SERVICE_MANAGEMENT_FRAMEWORK}")
set_target_properties(Alright PROPERTIES
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/resources/Info.plist.in"
    XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED NO)
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/modules")
foreach(target IN ITEMS Alright AlrightDaemon AlrightFinderSync AlrightIconGenerator)
    target_compile_options(${target} PRIVATE -emit-module-path "${CMAKE_BINARY_DIR}/modules/${target}.swiftmodule" -emit-module-dependencies-path "${CMAKE_BINARY_DIR}/CMakeFiles/${target}.emit-module.d")
    target_link_options(${target} PRIVATE -target "${ALRIGHT_ARCH}-apple-macosx${CMAKE_OSX_DEPLOYMENT_TARGET}")
endforeach()
find_package(Python3 REQUIRED COMPONENTS Interpreter)
file(GLOB_RECURSE ALRIGHT_OFFICE_SOURCES CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/resources/OfficeTemplates/*")
set(ALRIGHT_OFFICE_OUTPUTS)
foreach(format IN ITEMS docx xlsx pptx odt ods odp)
    list(APPEND ALRIGHT_OFFICE_OUTPUTS "${CMAKE_BINARY_DIR}/generated/OfficeTemplates/Blank.${format}")
endforeach()
add_custom_command(OUTPUT ${ALRIGHT_OFFICE_OUTPUTS}
    COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_SOURCE_DIR}/tools/BuildOfficeTemplates.py"
        "${CMAKE_SOURCE_DIR}/resources/OfficeTemplates" "${CMAKE_BINARY_DIR}/generated/OfficeTemplates"
    DEPENDS ${ALRIGHT_OFFICE_SOURCES} tools/BuildOfficeTemplates.py VERBATIM)
add_custom_target(AlrightBundle ALL
    COMMAND "${CMAKE_COMMAND}" -E make_directory "$<TARGET_BUNDLE_DIR:Alright>/Contents/Resources"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "$<TARGET_BUNDLE_DIR:Alright>/Contents/Resources/Legal"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "$<TARGET_BUNDLE_DIR:Alright>/Contents/Library/LaunchAgents"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${CMAKE_SOURCE_DIR}/LICENSE"
        "${CMAKE_SOURCE_DIR}/LICENSING.md" "${CMAKE_SOURCE_DIR}/MODEL_LICENSES.md"
        "${CMAKE_SOURCE_DIR}/THIRD_PARTY_NOTICES.md" "$<TARGET_BUNDLE_DIR:Alright>/Contents/Resources/Legal"
    COMMAND "${CMAKE_COMMAND}" -E copy_directory "${CMAKE_SOURCE_DIR}/LICENSES"
        "$<TARGET_BUNDLE_DIR:Alright>/Contents/Resources/Legal/LICENSES"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${ALRIGHT_ICON}" "$<TARGET_BUNDLE_DIR:Alright>/Contents/Resources/Alright.icns"
    COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${CMAKE_BINARY_DIR}/generated/com.iisacc.Alright.worker.plist" "${CMAKE_BINARY_DIR}/generated/com.iisacc.Alright.login.plist" "$<TARGET_BUNDLE_DIR:Alright>/Contents/Library/LaunchAgents"
    COMMAND "${CMAKE_COMMAND}" -E copy_directory "${CMAKE_SOURCE_DIR}/resources/DocumentTemplates" "$<TARGET_BUNDLE_DIR:Alright>/Contents/Resources/DocumentTemplates"
    COMMAND "${CMAKE_COMMAND}" -E copy_directory "${CMAKE_BINARY_DIR}/generated/OfficeTemplates" "$<TARGET_BUNDLE_DIR:Alright>/Contents/Resources/DocumentTemplates"
    COMMAND "${CMAKE_COMMAND}" "-DSOURCE=$<TARGET_FILE:AlrightDaemon>.dSYM"
        "-DDESTINATION=${CMAKE_BINARY_DIR}/symbols/AlrightDaemon.dSYM"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/MoveDebugSymbols.cmake"
    COMMAND "${CMAKE_COMMAND}" "-DSOURCE=$<TARGET_FILE:Alright>.dSYM"
        "-DDESTINATION=${CMAKE_BINARY_DIR}/symbols/Alright.dSYM"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/MoveDebugSymbols.cmake"
    COMMAND "${CMAKE_COMMAND}" "-DSOURCE=$<TARGET_FILE:AlrightFinderSync>.dSYM"
        "-DDESTINATION=${CMAKE_BINARY_DIR}/symbols/AlrightFinderSync.dSYM"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/MoveDebugSymbols.cmake"
    COMMAND "${CMAKE_COMMAND}" "-DSOURCE=$<TARGET_FILE:AlrightDaemon>.d"
        "-DDESTINATION=${CMAKE_BINARY_DIR}/CMakeFiles/AlrightDaemon.swift-link.d"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/MoveDebugSymbols.cmake"
    COMMAND "${CMAKE_COMMAND}" "-DSOURCE=$<TARGET_FILE:Alright>.d"
        "-DDESTINATION=${CMAKE_BINARY_DIR}/CMakeFiles/Alright.swift-link.d"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/MoveDebugSymbols.cmake"
    COMMAND "${CMAKE_COMMAND}" "-DSOURCE=$<TARGET_FILE:AlrightFinderSync>.d"
        "-DDESTINATION=${CMAKE_BINARY_DIR}/CMakeFiles/AlrightFinderSync.swift-link.d"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/MoveDebugSymbols.cmake"
    ${ALRIGHT_PROFILE_COMMANDS}
    COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_SOURCE_DIR}/tools/BundleNative.py"
        "$<TARGET_BUNDLE_DIR:Alright>" "${ALRIGHT_SIGNING_IDENTITY}" "${ALRIGHT_SIGNING_TIMESTAMP}"
        "$<TARGET_FILE:iiSDKCore::Observation>"
    COMMAND /usr/bin/codesign --force ${ALRIGHT_SIGNING_TIMESTAMP} --options runtime --sign "${ALRIGHT_SIGNING_IDENTITY}"
        --identifier com.iisacc.Alright --entitlements "${CMAKE_BINARY_DIR}/Helper.entitlements" "$<TARGET_FILE:AlrightDaemon>"
    COMMAND /usr/bin/codesign --force ${ALRIGHT_SIGNING_TIMESTAMP} --options runtime --sign "${ALRIGHT_SIGNING_IDENTITY}"
        --entitlements "${CMAKE_BINARY_DIR}/FinderSync.entitlements" "$<TARGET_BUNDLE_DIR:AlrightFinderSync>"
    COMMAND /usr/bin/codesign --force ${ALRIGHT_SIGNING_TIMESTAMP} --options runtime --sign "${ALRIGHT_SIGNING_IDENTITY}"
        --entitlements "${CMAKE_BINARY_DIR}/App.entitlements" "$<TARGET_BUNDLE_DIR:Alright>"
    DEPENDS Alright AlrightDaemon AlrightFinderSync "${ALRIGHT_ICON}" ${ALRIGHT_OFFICE_OUTPUTS}
    VERBATIM)
add_custom_target(AlrightRegisterExtension
    COMMAND /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
        -f "$<TARGET_BUNDLE_DIR:Alright>"
    COMMAND /usr/bin/pluginkit -a "$<TARGET_BUNDLE_DIR:AlrightFinderSync>"
    DEPENDS AlrightBundle VERBATIM)
if(ALRIGHT_APP_STORE)
    add_custom_target(AlrightAppStorePackage
        COMMAND "${Python3_EXECUTABLE}" -B "${CMAKE_SOURCE_DIR}/tools/PackageAppStore.py"
            "${CMAKE_BINARY_DIR}" --installer-identity "${ALRIGHT_INSTALLER_IDENTITY}"
        DEPENDS AlrightBundle VERBATIM)
endif()

include(CTest)
if(BUILD_TESTING)
    add_executable(AlrightTests ${ALRIGHT_SHARED} ${ALRIGHT_DOCUMENT_SERVICE} App/Daemon/DocumentWorker.swift App/Daemon/TerminalService.swift App/Tools/TerminalCLI.swift src/finder_extension/FinderSync.swift tests/Tests.swift tests/TerminalTests.swift)
    target_compile_options(AlrightTests PRIVATE -parse-as-library -emit-module-path "${CMAKE_BINARY_DIR}/modules/AlrightTests.swiftmodule" -emit-module-dependencies-path "${CMAKE_BINARY_DIR}/CMakeFiles/AlrightTests.emit-module.d")
    target_link_options(AlrightTests PRIVATE -target "${ALRIGHT_ARCH}-apple-macosx${CMAKE_OSX_DEPLOYMENT_TARGET}")
    target_link_libraries(AlrightTests PRIVATE "${APPKIT_FRAMEWORK}" "${FINDER_SYNC_FRAMEWORK}")
    foreach(suite IN ITEMS ResourceLayout NewText Documents Requests FinderMenu Worker Terminal)
        add_test(NAME Alright.${suite} COMMAND AlrightTests ${suite} "${CMAKE_SOURCE_DIR}/resources/.state/test-fixtures/swift-tests" "${CMAKE_BINARY_DIR}/bin/Alright.app/Contents/Resources/DocumentTemplates")
    endforeach()
    add_executable(AlrightDocumentFixture ${ALRIGHT_SHARED} tools/GenerateDocumentFixture.swift)
    target_compile_options(AlrightDocumentFixture PRIVATE -parse-as-library -emit-module-path "${CMAKE_BINARY_DIR}/modules/AlrightDocumentFixture.swiftmodule" -emit-module-dependencies-path "${CMAKE_BINARY_DIR}/CMakeFiles/AlrightDocumentFixture.emit-module.d")
    target_link_options(AlrightDocumentFixture PRIVATE -target "${ALRIGHT_ARCH}-apple-macosx${CMAKE_OSX_DEPLOYMENT_TARGET}")
    target_link_libraries(AlrightDocumentFixture PRIVATE "${APPKIT_FRAMEWORK}")
    add_test(NAME Alright.OfficePackages COMMAND "${Python3_EXECUTABLE}" -B
        "${CMAKE_SOURCE_DIR}/tests/test_office_packages.py" "${CMAKE_BINARY_DIR}" "${CMAKE_SOURCE_DIR}/resources/.state/test-fixtures")
    add_test(NAME Alright.Bundle COMMAND "${Python3_EXECUTABLE}" -B
        "${CMAKE_CURRENT_SOURCE_DIR}/tests/test_bundle.py" "${CMAKE_BINARY_DIR}")
    add_executable(AlrightSettingsTests tests/SettingsTests.cpp App/Settings/SettingsViewModel.cpp App/Settings/BackgroundServicesMac.mm App/Tools/ServiceControl.mm)
    target_include_directories(AlrightSettingsTests PRIVATE "${CMAKE_SOURCE_DIR}/App/Settings" "${CMAKE_SOURCE_DIR}/App/Tools")
    target_compile_features(AlrightSettingsTests PRIVATE cxx_std_23)
    target_compile_options(AlrightSettingsTests PRIVATE "$<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>")
    target_link_libraries(AlrightSettingsTests PRIVATE iiSDKCore::Observation "${APPKIT_FRAMEWORK}" "${SERVICE_MANAGEMENT_FRAMEWORK}")
    add_test(NAME Alright.Settings COMMAND AlrightSettingsTests)
    add_executable(AlrightSettingsBridgeTests tests/SettingsBridgeTests.mm)
    target_include_directories(AlrightSettingsBridgeTests PRIVATE "${CMAKE_SOURCE_DIR}/App/Settings")
    target_compile_features(AlrightSettingsBridgeTests PRIVATE cxx_std_23)
    target_compile_options(AlrightSettingsBridgeTests PRIVATE -fobjc-arc)
    target_link_libraries(AlrightSettingsBridgeTests PRIVATE AlrightSettingsNative iiSDKCore::Observation
        "${APPKIT_FRAMEWORK}" "${SERVICE_MANAGEMENT_FRAMEWORK}")
    add_test(NAME Alright.SettingsBridge COMMAND AlrightSettingsBridgeTests)
    add_executable(AlrightSettingsPresentationTests App/Settings/SettingsPresentationModel.swift tests/SettingsPresentationTests.swift)
    target_compile_options(AlrightSettingsPresentationTests PRIVATE -parse-as-library
        -emit-module-path "${CMAKE_BINARY_DIR}/modules/AlrightSettingsPresentationTests.swiftmodule"
        -emit-module-dependencies-path "${CMAKE_BINARY_DIR}/CMakeFiles/AlrightSettingsPresentationTests.emit-module.d")
    target_link_options(AlrightSettingsPresentationTests PRIVATE -target "${ALRIGHT_ARCH}-apple-macosx${CMAKE_OSX_DEPLOYMENT_TARGET}")
    add_test(NAME Alright.SettingsPresentation COMMAND AlrightSettingsPresentationTests)
    add_test(NAME Alright.BackgroundBundle COMMAND "${Python3_EXECUTABLE}" -B
        "${CMAKE_CURRENT_SOURCE_DIR}/tests/test_background_bundle.py" "${CMAKE_BINARY_DIR}")
    add_test(NAME Alright.AppStorePackaging COMMAND "${Python3_EXECUTABLE}" -B
        "${CMAKE_CURRENT_SOURCE_DIR}/tests/test_appstore_package.py")
endif()

include(cmake/single-app/SingleApp.cmake)
cmake_language(DEFER CALL product_single_app Alright "bin")

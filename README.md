# Alright

**From the moment you create a file in Finder to the moment you organize it, it is a macOS utility that completes necessary tasks with a right-click.**

Brand slogan draft: **Alright. Right where you click.**

It is currently a macOS-only utility whose workflow starts with **right-click an empty space in Finder → Alright**. It creates documents or opens a terminal window or tab in that folder. A user-session background service handles Finder requests independently of the settings app. It supports 16 document formats: TXT, Markdown, RTF, PDF, DOCX, XLSX, PPTX, ODT, ODS, ODP, JSON, CSV, HTML, SVG, Photoshop PSD, and Illustrator AI. The settings window uses SwiftUI; the Finder adapter and background service use Swift and macOS frameworks. Qt is not required.

<a id="빌드와-실행"></a>

## Build and run

The build requires macOS, C++23, Swift 6, Xcode, CMake 3.31 or later, Ninja, Python 3, the installed iiSDKCore and iiFileProvider Swift packages, and a valid signing certificate. Python is used for build and test tooling; it is not required by the deployed app.

```sh
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug -DBUILD_TESTING=ON -DALRIGHT_APP_STORE=OFF
cmake --build build
ctest --test-dir build --output-on-failure
cmake --build build --target AlrightRegisterExtension
open build/bin/Alright.app
```

When switching to an existing Unix Makefiles build tree, run one time   `cmake --fresh -S . -B build -G Ninja` initially. Swift Intermediate files for module, debug symbols, and icon creation are also placed in `build/`.

The editable app icon is `resources/AppIcon/Alright.ai`, with a vector SVG copy and a 1024 × 1024 PNG master alongside it. The PNG fills the complete square with opaque artwork, without an outer border or transparent padding. `AlrightIconGenerator` resamples this master into the ten standard iconset representations, and `iconutil` packages them into the app's `Alright.icns`. Re-exporting the PNG from Illustrator and rebuilding updates the bundled icon before signing. `Alright.Bundle` validates the master's dimensions and opacity, every generated representation, and the generated-to-bundled ICNS identity.

The host bundle declares `CFBundleIcons → CFBundlePrimaryIcon → CFBundleSymbolName = folder` for Finder's sidebar. Registered folders such as Workspace display the native folder SF Symbol. `Alright.Bundle` checks this declaration together with the application's ICNS artwork so rebuilding cannot replace folder symbols with the Alright app icon.

The default signing configuration is the `Developer ID Application: MUYEONG YUN (5U49ST9XZH)` held locally. In other development environments, CMake's `ALRIGHT_SIGNING_IDENTITY` and `ALRIGHT_TEAM_ID` are specified together. Since apps and extensions from the same team share a container, ad-hoc signing is not used as a replacement. Set `ALRIGHT_APP_STORE=ON` for the sandboxed App Store workflow and use an Apple Distribution app signing identity. The signed installer package uses a separate Mac Installer Distribution identity. Build and package instructions are in [App Store distribution](docs/AppStoreDistribution.md).

1. Enable Alright in macOS System Settings under Login Items & Extensions → Finder Extensions, and allow its background service if the system requests approval.
2. Open Alright once to register the on-demand service. Choose a compatible **Terminal** app if desired; **Launch at login** controls whether the service starts immediately at login.
3. Open any filesystem folder in Finder and **right-click empty space → Alright → select the desired document type or terminal window/tab**. The on-demand service handles requests even after the settings app quits and even when Launch at login is off.
4. If the sandboxed App Store build needs access, allow the target folder or one of its parent folders in the system picker. Saved grants are reused. Filesystem, privacy and read-only restrictions still apply.
5. The direct build starts Finder filename editing if its accessibility permission is available. Otherwise, and in the App Store build, the created file is selected; press Return to rename it. Existing names are preserved by adding ` 2`, ` 3`, and so on. See [document creation](docs/DocumentCreation.md) for format details.

The service is a separate per-user LaunchAgent, not the settings application. macOS can revoke background-service authorization; if it does, Finder reports that the service is unavailable. The app executable accepts `status`, `register-worker`, `unregister-worker`, `enable-login`, and `disable-login` commands without opening a window. `terminal-window <absolute-path>` and `terminal-tab <absolute-path>` dispatch the corresponding action to the worker. See [background operation](docs/BackgroundOperation.md) and [terminal integration](docs/TerminalIntegration.md).

The only app bundle is `build/bin/Alright.app`; it contains the Finder extension, a plain background executable, LaunchAgent definitions and the signed native SDK libraries. The direct build uses Developer ID signing and hardened runtime. The App Store configuration sandboxes the app, extension and background executable and uses manual Finder renaming. Its signed `.pkg` is created directly from the canonical app in `build/appstore/`. Local direct builds omit timestamps and notarization; building or testing does not constitute App Store approval or actual Finder validation.

- Document: [Product and Technology Blueprint](docs/BLUEPRINT.md); Content: User, feature scope, right-click structure, native architecture, SDK utilization, monetization
- Document: [Execution and Verification Plan](docs/DELIVERY.md); Content: Technical proof, implementation order, acceptance criteria, failure handling, release gate
- Document: [Finder New Text Implementation](docs/FinderNewText.md); Content: Permission and extension structure, testing, actual Finder execution evidence
- Document: [Various Document Creation](docs/DocumentCreation.md); Content: Alright submenu, 16 format, screen size, Finder name edit
- Document: [Background operation](docs/BackgroundOperation.md); Content: On-demand service, login startup and authorization
- Document: [Terminal integration](docs/TerminalIntegration.md); Content: Application selection, Finder actions and macOS services
- Document: [Create Office document](docs/OfficeDocuments.md); Content: DOCX · XLSX · PPTX · ODT · ODS · ODP ,  XML  original and packaging/verification
- Document: [Hello World implementation](docs/HelloWorld.md); Content: Past verification record of initial host app implementation
- Document: [Single app build](docs/SingleAppBuild.md); Content: Output path, rebuild/sign rules
- Document: [App Store distribution](docs/AppStoreDistribution.md); Content: Sandboxed Finder workflow, distribution signing, installer package and verification

<a id="핵심-결정"></a>

## Core decision

- The product is a macOS-specific Finder extension. It supports document creation and terminal access; path copy and destination copy/move remain future scopes.
- Finder Sync monitors the system root and mounted volumes; menu display and filesystem access are separate. See [global Finder menu](docs/GlobalFinderMenu.md) for platform limits and verification status.
- SwiftUI owns the native settings view; the existing iiSDK view model and macOS adapters implement the login setting, Finder integration and background worker without Qt.
- Basic file operations work without accounts and servers. Paid features and pricing are business hypotheses to validate.
- Create documents in Finder folders permitted by macOS. Finder selects each result and starts filename editing when the applicable permission is available. Path copy, file copy, and move are subsequent scopes.

Blueprint creation date: 2026-09-20. Swift transition date: 2026-09-25. Facts verified in technical documentation, product design hypotheses, and unverified items are distinguished in each document.

<!-- workspace-docs:readme:start -->
## Documentation entry points

- Human overview: this English `README.md`.
- Agent instructions: [AGENT.md](AGENT.md).
- Human documentation: [documentation index](docs/README.md).
- Structured agent documentation: [agent index](docs/agent-index.json).
<!-- workspace-docs:readme:end -->

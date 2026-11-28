"""Check the packaged background-service contract without starting the app."""

from pathlib import Path
import plistlib
import subprocess
import sys
import unittest

APP = Path(sys.argv.pop(1)) / "bin/Alright.app/Contents"
BUILD = APP.parents[2]


class BackgroundBundleTests(unittest.TestCase):
    def test_worker_is_on_demand_and_login_is_optional(self):
        agents = APP / "Library/LaunchAgents"
        with (agents / "com.iisacc.Alright.worker.plist").open("rb") as file:
            worker = plistlib.load(file)
        with (agents / "com.iisacc.Alright.login.plist").open("rb") as file:
            login = plistlib.load(file)
        self.assertEqual(worker["BundleProgram"], "Contents/MacOS/AlrightDaemon")
        self.assertFalse(worker.get("RunAtLoad", False))
        cache = dict(line.split("=", 1) for line in (BUILD / "CMakeCache.txt").read_text().splitlines()
                     if line and not line.startswith(("#", "//")) and "=" in line)
        service = cache["ALRIGHT_TEAM_ID:STRING"] + ".com.iisacc.Alright.worker"
        self.assertEqual(worker["MachServices"], {service: True})
        self.assertEqual(login["BundleProgram"], worker["BundleProgram"])
        self.assertTrue(login["RunAtLoad"])
        self.assertIn("--login", login["ProgramArguments"])
        self.assertTrue((APP / "MacOS/AlrightDaemon").is_file())
        sections = subprocess.check_output(["/usr/bin/otool", "-l", str(APP / "MacOS/AlrightDaemon")], text=True)
        self.assertIn("sectname __info_plist", sections)

    def test_settings_view_uses_swiftui_and_the_bundled_icon(self):
        view = (BUILD.parent / "App/Settings/SettingsView.swift").read_text()
        self.assertEqual(view.count('Toggle("Launch at login"'), 1)
        self.assertIn('.toggleStyle(.checkbox)', view)
        self.assertIn('.fileImporter(', view)
        self.assertIn('Button("Choose…")', view)
        self.assertIn('url(forResource: "Alright", withExtension: "icns")', view)
        self.assertTrue((APP / "Resources/Alright.icns").is_file())
        dependencies = subprocess.check_output(["/usr/bin/otool", "-L", str(APP / "MacOS/Alright")], text=True)
        self.assertIn("/System/Library/Frameworks/SwiftUI.framework/", dependencies)


if __name__ == "__main__":
    unittest.main()

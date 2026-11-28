"""Bundle and sign the native SDK dependency closure in the canonical app."""

import importlib.util
from pathlib import Path
import subprocess
import sys


def main():
    """Copy and sign the SDK's transitive native library closure in the app."""
    app, identity, timestamp, *libraries = sys.argv[1:]
    app = Path(app)
    libraries = [Path(path) for path in libraries]
    deployer = Path(__file__).resolve().parents[1] / "cmake/single-app/deploy_macos.py"
    spec = importlib.util.spec_from_file_location("product_deploy_macos", deployer)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    sources = module.prepare_native(app, libraries, [path.parent for path in libraries])
    module.prune_native(app)
    for name in sources:
        subprocess.run(["/usr/bin/codesign", "--force", timestamp, "--options", "runtime",
                        "--sign", identity, str(app / "Contents/Frameworks" / name)], check=True)


if __name__ == "__main__":
    main()

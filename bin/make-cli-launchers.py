#!/usr/bin/env python3
"""Build native macOS Ghostty wrapper .app bundles for terminal CLIs."""
import shutil
import subprocess
from pathlib import Path

LSREGISTER = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
LOCAL_BIN = Path.home() / ".local" / "bin"
GHOSTTY_ICON = "/Applications/Ghostty.app/Contents/Resources/Ghostty.icns"

APPS = [
    {
        "app_name": "Codex CLI",
        "exec_name": "CodexCLI",
        "bundle_id": "local.maci3.codex-cli",
        "icon_candidates": [
            "/Applications/ChatGPT.app/Contents/Resources/electron.icns",
            GHOSTTY_ICON,
        ],
        "bin": LOCAL_BIN / "codex",
    },
    {
        "app_name": "Antigravity CLI",
        "exec_name": "AntigravityCLI",
        "bundle_id": "local.maci3.antigravity-cli",
        "icon_candidates": [
            "/Applications/Antigravity.app/Contents/Resources/icon.icns",
            GHOSTTY_ICON,
        ],
        "bin": LOCAL_BIN / "agy",
    },
    {
        "app_name": "LazySQL",
        "exec_name": "LazySQL",
        "bundle_id": "local.maci3.lazysql",
        "icon_candidates": [GHOSTTY_ICON],
        "bin": LOCAL_BIN / "lazysql",
        "direct": False,
    },
    {
        "app_name": "切换桌面风格",
        "exec_name": "TaiModeToggle",
        "bundle_id": "local.maci3.tai-mode-toggle",
        "icon_candidates": [
            "/Applications/AeroSpace.app/Contents/Resources/AppIcon.icns",
            GHOSTTY_ICON,
        ],
        "bin": LOCAL_BIN / "tai-mode",
        "direct": True,
        "direct_args": ["toggle"],
    },
]


def pick_icon(candidates):
    for p in candidates:
        if Path(p).exists():
            return p
    return None


def main():
    for a in APPS:
        if not a["bin"].exists():
            print(f"[skip] {a['app_name']}: binary not found at {a['bin']}")
            continue

        app_dir = Path("/Applications") / f"{a['app_name']}.app"
        macos_dir = app_dir / "Contents" / "MacOS"
        res_dir = app_dir / "Contents" / "Resources"
        if app_dir.exists():
            shutil.rmtree(app_dir)
        macos_dir.mkdir(parents=True)
        res_dir.mkdir(parents=True)

        if a.get("direct"):
            bin_esc = str(a["bin"]).replace("\\", "\\\\").replace('"', '\\"')
            extra = ", ".join(f'"{arg}"' for arg in a.get("direct_args", []))
            extra_part = f", {extra}" if extra else ""
            c_src = (
                "#include <unistd.h>\n"
                "int main(void) {\n"
                "    char *argv[] = {\n"
                f'        "{bin_esc}"{extra_part}, NULL\n'
                "    };\n"
                f'    execv("{bin_esc}", argv);\n'
                "    return 1;\n"
                "}\n"
            )
        else:
            tai_ghostty_esc = str(LOCAL_BIN / "tai-ghostty").replace("\\", "\\\\").replace('"', '\\"')
            home_esc = str(Path.home()).replace("\\", "\\\\").replace('"', '\\"')
            cmd = f'exec "{a["bin"]}"'
            cmd_esc = cmd.replace("\\", "\\\\").replace('"', '\\"')
            c_src = (
                "#include <unistd.h>\n"
                "int main(void) {\n"
                "    char *argv[] = {\n"
                f'        "{tai_ghostty_esc}", "--cwd", "{home_esc}", "--cmd", "{cmd_esc}",\n'
                "        NULL\n"
                "    };\n"
                f'    execv("{tai_ghostty_esc}", argv);\n'
                "    return 1;\n"
                "}\n"
            )
        c_path = Path(f"/tmp/{a['exec_name']}.c")
        c_path.write_text(c_src, encoding="utf-8")
        subprocess.run(["clang", "-O2", str(c_path), "-o", str(macos_dir / a["exec_name"])], check=True)
        c_path.unlink()

        icon = pick_icon(a["icon_candidates"])
        if icon:
            shutil.copy2(icon, res_dir / "AppIcon.icns")

        plist = f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>{a['app_name']}</string>
    <key>CFBundleDisplayName</key>
    <string>{a['app_name']}</string>
    <key>CFBundleIdentifier</key>
    <string>{a['bundle_id']}</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleExecutable</key>
    <string>{a['exec_name']}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
"""
        (app_dir / "Contents" / "Info.plist").write_text(plist, encoding="utf-8")
        subprocess.run(["codesign", "--force", "--deep", "--sign", "-", str(app_dir)], check=True)
        subprocess.run([LSREGISTER, "-f", str(app_dir)], check=False)
        print(f"[ok] Built {app_dir}")


if __name__ == "__main__":
    main()

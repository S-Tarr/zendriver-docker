import asyncio
import os
import subprocess

import zendriver as zd

DEFAULT_BROWSER_ARGS = (
    "--enable-features=UseOzonePlatform",
    "--ozone-platform=wayland",
)
FALSE_VALUES = {"0", "false", "no", "off"}


def get_browser_args() -> list[str]:
    raw_args = os.environ.get("ZENDRIVER_BROWSER_ARGS")
    if raw_args is None:
        return list(DEFAULT_BROWSER_ARGS)
    if not raw_args.strip():
        return []
    return [arg.strip() for arg in raw_args.split(",") if arg.strip()]


def get_browser_sandbox() -> bool:
    raw_sandbox = os.environ.get("ZENDRIVER_SANDBOX")
    if raw_sandbox is None:
        return True
    return raw_sandbox.strip().lower() not in FALSE_VALUES


async def start_browser() -> zd.Browser:
    browser = await zd.start(
        browser_args=get_browser_args(),
        sandbox=get_browser_sandbox(),
    )
    return browser


async def main() -> None:
    print(f"Zendriver Docker demo (zendriver {zd.__version__})")
    chrome_version = " ".join(
        (
            subprocess.run(
                ["google-chrome-stable", "--version"], stdout=subprocess.PIPE
            )
            .stdout.decode("utf-8")
            .split(" ")[:3]
        )
    )
    print(
        f"{chrome_version} {os.uname().machine} ({os.uname().sysname} {os.uname().release})\n"
    )

    print("Starting browser...")
    browser = await start_browser()
    print("Browser successfully started!")

    print("Visiting https://example.com...")
    page = await browser.get("https://example.com")
    print("Page loaded successfully!\n")

    await page.update_target()
    assert page.target
    print("Page title:", page.target.title)

    print(
        (
            "\nDemo complete.\n"
            "- Try using a VNC viewer to visit the Docker container's built-in VNC server at http://localhost:5910.\n"
            "- VNC allows for easy debugging and inspection of the browser window.\n"
            "- For some tasks which may not be fully possible to automate, it can also be used to manually interact with the browser.\n\n"
            "When you are done, press Ctrl+C to exit the demo."
        )
    )
    await asyncio.Future()  # wait forever


if __name__ == "__main__":
    asyncio.run(main())

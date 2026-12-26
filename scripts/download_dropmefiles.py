#!/usr/bin/env python3
"""Download a DropMeFiles share using its normal web interface.

This deliberately does not solve or bypass CAPTCHA challenges.
"""
from __future__ import annotations

import os
import re
import sys
from pathlib import Path
from urllib.parse import urlparse

from playwright.sync_api import TimeoutError as PlaywrightTimeoutError
from playwright.sync_api import sync_playwright


MAX_BYTES = int(os.environ.get("MAX_DOWNLOAD_BYTES", str(9 * 1024**3)))
SHARE_RE = re.compile(r"^/[A-Za-z0-9]{5}(?:/[^/]*)?/?$")


def fail(message: str, code: int = 1) -> None:
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(code)


def validate_share_url(value: str) -> str:
    parsed = urlparse(value.strip())
    if (
        parsed.scheme != "https"
        or parsed.hostname not in {"dropmefiles.com", "www.dropmefiles.com"}
        or parsed.port not in (None, 443)
        or parsed.username
        or parsed.password
        or not SHARE_RE.fullmatch(parsed.path)
        or parsed.query
        or parsed.fragment
    ):
        fail("Ожидается ссылка вида https://dropmefiles.com/ABCDE (ровно 5 символов кода).")
    return f"https://dropmefiles.com{parsed.path}"


def visible(locator) -> bool:
    try:
        return locator.count() > 0 and locator.first.is_visible()
    except Exception:
        return False


def captcha_present(page) -> bool:
    frames = page.locator(
        'iframe[src*="recaptcha"], iframe[title*="reCAPTCHA" i], '
        'iframe[src*="hcaptcha"]'
    )
    if any(frames.nth(i).is_visible() for i in range(min(frames.count(), 5))):
        return True

    for phrase in ("подтвердите, что вы не робот", "please confirm that you are not a robot"):
        loc = page.get_by_text(re.compile(re.escape(phrase), re.I))
        if visible(loc):
            return True
    return False


def visible_download_controls(page) -> list:
    candidates = [
        page.locator("a.fileDownload:visible"),
        page.locator("button:visible").filter(has_text=re.compile(r"download|скачать", re.I)),
        page.locator("a:visible").filter(has_text=re.compile(r"download|скачать", re.I)),
        page.locator('[role="button"]:visible').filter(has_text=re.compile(r"download|скачать", re.I)),
        page.get_by_text(re.compile(r"^\s*(download|скачать)\s*$", re.I)),
    ]
    result = []
    seen = set()
    for locator in candidates:
        try:
            for i in range(min(locator.count(), 20)):
                item = locator.nth(i)
                if item.is_visible():
                    key = item.evaluate("(el) => el.tagName + ':' + (el.id || '') + ':' + (el.className || '') + ':' + (el.textContent || '').trim()")
                    if key not in seen:
                        seen.add(key)
                        result.append(item)
        except Exception:
            continue
    return result


def main() -> None:
    share_url = validate_share_url(os.environ.get("DROPMEFILES_URL", ""))
    password = os.environ.get("DROPMEFILES_PASSWORD", "")
    output_dir = Path(os.environ.get("OUTPUT_DIR", "incoming"))
    output_dir.mkdir(parents=True, exist_ok=True)

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        context = browser.new_context(accept_downloads=True, locale="en-US")
        page = context.new_page()
        page.set_default_timeout(15_000)

        try:
            response = page.goto(share_url, wait_until="domcontentloaded", timeout=60_000)
            if response is not None and response.status >= 400:
                fail(f"DropMeFiles вернул HTTP {response.status}. Ссылка может быть удалена или просрочена.")
            page.wait_for_timeout(5000)

            if captcha_present(page):
                fail("DropMeFiles показал CAPTCHA. Автоматическая загрузка остановлена; CAPTCHA не обходится.")

            password_inputs = page.locator('input[type="password"]:visible')
            if password_inputs.count():
                if not password:
                    fail("Эта ссылка защищена паролем. Добавьте пароль в поле workflow «Password».")
                password_inputs.first.fill(password)
                password_inputs.first.press("Enter")
                page.wait_for_timeout(4000)
                if captcha_present(page):
                    fail("После ввода пароля DropMeFiles потребовал CAPTCHA. Автоматическая загрузка остановлена.")
                if page.locator('input[type="password"]:visible').count():
                    fail("DropMeFiles не принял пароль или ссылка недоступна.")

            # Wait briefly for the share page's file list and download controls.
            try:
                page.wait_for_function(
                    """() => [...document.querySelectorAll('a,button,[role="button"]')]
                      .some(e => /download|скачать/i.test((e.innerText || '') + ' ' + (e.getAttribute('class') || '')))""",
                    timeout=30_000,
                )
            except PlaywrightTimeoutError:
                pass

            if captcha_present(page):
                fail("DropMeFiles показал CAPTCHA. Автоматическая загрузка остановлена.")

            controls = visible_download_controls(page)
            if not controls:
                title = (page.title() or "").strip()
                body = re.sub(r"\s+", " ", page.locator("body").inner_text()[:700]).strip()
                fail(f"Не найдена кнопка скачивания. Заголовок: {title!r}. Фрагмент страницы: {body!r}")

            last_error = None
            downloaded = None
            # The page normally exposes a main DOWNLOAD action. Try visible controls
            # in DOM order; the first successful browser download wins.
            for control in controls:
                try:
                    with page.expect_download(timeout=120_000) as download_info:
                        control.click(timeout=10_000)
                    downloaded = download_info.value
                    break
                except Exception as exc:
                    last_error = exc
                    if captcha_present(page):
                        fail("Во время скачивания появилась CAPTCHA. Автоматическая загрузка остановлена.")
                    continue

            if downloaded is None:
                fail(f"Не удалось начать скачивание через интерфейс DropMeFiles. Последняя ошибка: {last_error}")

            suggested = Path(downloaded.suggested_filename or "dropmefiles-download").name
            if not suggested or suggested in {".", ".."}:
                suggested = "dropmefiles-download"
            destination = output_dir / suggested
            downloaded.save_as(str(destination))

            if not destination.is_file() or destination.stat().st_size == 0:
                fail("Скачанный файл пуст или не был сохранён.")
            if destination.stat().st_size > MAX_BYTES:
                destination.unlink(missing_ok=True)
                fail(f"Файл превышает лимит GitHub Actions artifact ({MAX_BYTES} байт).")

            with destination.open("rb") as stream:
                header = stream.read(1024).lstrip().lower()
            if header.startswith(b"<!doctype html") or header.startswith(b"<html"):
                destination.unlink(missing_ok=True)
                fail("Вместо файла получена HTML-страница (ошибка, пароль или перенаправление).")

            print(f"DOWNLOAD_OK={destination}")
            print(f"DOWNLOAD_SIZE={destination.stat().st_size}")
            print(f"DOWNLOAD_NAME={destination.name}")
        finally:
            context.close()
            browser.close()


if __name__ == "__main__":
    main()

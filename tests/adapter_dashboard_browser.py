"""Optional actual Chromium browser check, offline and in an ephemeral profile.

Requires Playwright Python and either installed Chromium or --binary pointing
to an independently installed browser. Never connects to a host app profile.
"""
import argparse
import json
from pathlib import Path
from playwright.sync_api import sync_playwright

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("html",type=Path)
p.add_argument("--binary",type=Path)
p.add_argument("--screenshots",type=Path)
args=p.parse_args()
with sync_playwright() as play:
    options={"headless":True,"args":["--disable-background-networking","--disable-dev-shm-usage"]}
    if args.binary:
        options["executable_path"]=str(args.binary.absolute())
    browser=play.chromium.launch(**options)
    context=browser.new_context(viewport={"width":1440,"height":1040},accept_downloads=True)
    requests=[]
    def offline(route):
        if route.request.url.startswith(("file:","data:","blob:")):
            route.continue_()
        else:
            requests.append(route.request.url)
            route.abort()
    context.route("**/*",offline)
    page=context.new_page()
    errors=[]
    page.on("pageerror",lambda error:errors.append(str(error)))
    page.goto(args.html.resolve().as_uri(),wait_until="load")
    assert "景匣" in page.title()
    img=page.locator("#wall-art")
    assert img.evaluate("(img)=>img.complete && img.naturalWidth>0")
    initial=img.get_attribute("src")
    page.locator("#light").click()
    assert img.get_attribute("src")!=initial
    assert page.locator("#mode-label").inner_text().startswith("日间")
    page.locator("#dark").click()
    assert img.get_attribute("src")==initial
    page.locator("#search").fill("Atlas")
    assert page.locator("#apps button").count()==1
    page.locator("#apps button").click()
    assert "Atlas" in page.locator("#detail-name").inner_text()
    page.locator("#search").fill("")
    page.locator('[data-stage="map"]').click()
    assert page.locator("#mappings select").count()==3
    first=page.locator("#mappings select").first
    first.select_option("surface")
    assert "重新检查" in page.locator("#mapping-status").inner_text()
    with page.expect_download() as download:
        page.locator("#download-adapter").click()
    d=download.value
    spec=json.loads(d.path().read_text())
    assert spec["format"]=="scene.adapter/1" and spec["policy"]=="existing-colors"
    assert any(b["role"]=="surface" for b in spec["bindings"])
    page.locator('[data-stage="plan"]').click()
    assert "8 个选定" in page.locator("#plan-summary").inner_text()
    assert "原始" in page.locator("#plan-summary").inner_text()
    page.locator('[data-stage="transaction"]').click()
    assert "不属于此验证记录" in page.locator("#tx-summary").inner_text()
    page.locator("#apply-preview").click()
    assert "8 个隔离配置" in page.locator("#tx-status").inner_text()
    page.locator("#undo-preview").click()
    assert "字体大小保留" in page.locator("#tx-status").inner_text()
    page.locator('[data-stage="discover"]').click()
    page.locator("#apps button").filter(has_text="Kitty").click()
    if args.screenshots:
        args.screenshots.mkdir(parents=True,exist_ok=True)
        page.screenshot(path=str(args.screenshots/"control-center.png"),full_page=True)
    page.set_viewport_size({"width":390,"height":844})
    assert page.evaluate("document.documentElement.scrollWidth===window.innerWidth"),"mobile overflow"
    if args.screenshots:
        page.screenshot(path=str(args.screenshots/"control-center-mobile.png"),full_page=True)
    assert not errors,errors
    assert not requests,requests
    print("PASS real Chromium",browser.version,"offline light/dark, filter, unknown-app mapping/download, plan, apply/undo replay, desktop and mobile layout.")
    browser.close()

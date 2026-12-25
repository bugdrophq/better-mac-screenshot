// Run alongside the loopback-only static server described in README.md.
const { chromium, webkit } = require("playwright");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const url = "http://127.0.0.1:49507/";

async function verify(browser) {
  const options = {
    colorScheme: "light",
    reducedMotion: "reduce",
    hasTouch: true,
    viewport: { width: 1440, height: 900 },
  };
  const page = await browser.newPage(options);
  page.setDefaultTimeout(4500);
  const issues = [];
  page.on("pageerror", (e) => issues.push(e.message));
  page.on("response", (r) => {
    if (!r.ok() || !r.url().startsWith(url)) issues.push(r.url());
  });
  await page.goto(url);
  await page.evaluate(() => document.fonts.ready);
  assert(
    await page.evaluate(
      () =>
        matchMedia("(prefers-color-scheme: light)").matches &&
        getComputedStyle(document.body).backgroundColor ===
          "rgb(255, 252, 246)",
    ),
  );
  assert.equal(
    await page.locator(".cycle").getAttribute("aria-label"),
    "Play slideshow",
  );
  assert.equal(await page.locator("[data-slide]").count(), 6);
  for (const width of [1440, 1280, 1024, 850, 768, 430, 390, 375, 360, 320]) {
    await page.setViewportSize({ width, height: 844 });
    assert(
      await page.evaluate(() => {
        const box = document
          .querySelector("#example .sample")
          .getBoundingClientRect();
        const paper = document
          .querySelector("#example .papers")
          .getBoundingClientRect();
        return (
          document.documentElement.scrollWidth === innerWidth &&
          Math.abs(paper.height - box.height) < 1 &&
          Math.abs(paper.width - box.width) < 1 &&
          [...document.querySelectorAll("[data-slide]")].every(
            (b) => b.scrollWidth <= b.clientWidth + 1,
          )
        );
      }),
      "Overflow at " + width,
    );
  }
  for (const width of [1440, 390, 320]) {
    await page.setViewportSize({ width, height: 844 });
    for (const key of [
      "capture",
      "annotate",
      "card",
      "organize",
      "report",
      "shelf",
    ]) {
      await page.click("[data-slide=" + key + "]");
      await page.click("#hero-scene .zoom");
      await page.locator(".gallery ." + key).evaluate((i) => i.decode());
      assert(
        await page.evaluate(
          () =>
            document.querySelector("dialog").scrollWidth <=
            document.querySelector("dialog").clientWidth,
        ),
      );
      if (key === "card") {
        await page.focus(".cardlink");
        await page.keyboard.press("Enter");
        await page.locator(".gallery .sidebar").evaluate((i) => i.decode());
        await page.keyboard.press("ArrowRight");
        assert.equal(await page.locator("dialog :focus").count(), 1);
        await page.keyboard.press("ArrowRight");
        await page.locator(".gallery .report").waitFor();
        await page.keyboard.press("ArrowLeft");
        await page.keyboard.press("ArrowLeft");
        await page.locator(".gallery .card").waitFor();
      }
      await page.click("#size");
      assert.equal(await page.locator(".detail.big").count(), 1);
      await page.keyboard.press("ArrowRight");
      assert.equal(await page.locator(".detail.big").count(), 0);
      await page.click('dialog [data-move="-1"]');
      await page.keyboard.press("Escape");
      await page.locator("dialog").waitFor({ state: "hidden" });
    }
    await page.click("#tour");
    await page.locator(".gallery .capture").waitFor();
    await page.click(".close");
    await page.click("#poster");
    await page.locator(".gallery .card").waitFor();
    await page.click(".close");
    for (const [format, extension] of [
      ["pdf", "pdf"],
      ["md", "zip"],
    ]) {
      await page.click("[data-format=" + format + "]");
      await page.click("#example a:visible");
      assert(
        await page.evaluate(
          () =>
            document.querySelector("dialog").scrollWidth <=
            document.querySelector("dialog").clientWidth,
        ),
      );
      if (width === 390) {
        const [download] = await Promise.all([
          page.waitForEvent("download"),
          page.click("dialog a[download]"),
        ]);
        assert(
          fs
            .readFileSync(await download.path())
            .equals(
              fs.readFileSync(
                __dirname + "/public/examples/Checkout." + extension,
              ),
            ),
        );
      }
      if (format === "md") {
        await page.click("dialog [data-report]");
        assert.equal(await page.locator("dialog .sheet").count(), 2);
      }
      await page.click(".close");
    }
  }
  await page.locator("[data-slide=capture]").focus();
  await page.keyboard.press("ArrowLeft");
  assert.equal(
    await page.locator("[data-slide]:focus").getAttribute("data-slide"),
    "shelf",
  );
  await page.click(".cycle");
  await page
    .locator("[data-slide=capture][aria-pressed=true]")
    .waitFor({ timeout: 7500 });
  await page.click(".cycle");
  assert.deepEqual(issues, []);
  await page.close();

  const fallback = await browser.newPage({
    ...options,
    javaScriptEnabled: false,
  });
  await fallback.goto(url);
  for (const selector of [
    "#hero-scene .capture",
    "#example a[data-report]",
    "#agent",
  ])
    assert(await fallback.isVisible(selector));
  assert(!(await fallback.isVisible(".cycle")));
  await fallback.close();
}
(async () => {
  for (const engine of [chromium, webkit]) {
    const browser = await engine.launch({ headless: true });
    try {
      await verify(browser);
      console.log(engine.name(), browser.version(), "passed");
    } finally {
      await browser.close();
    }
  }
})();

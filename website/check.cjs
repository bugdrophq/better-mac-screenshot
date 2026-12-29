// Run alongside the loopback-only static server described in README.md.
const { chromium, webkit } = require("playwright");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const url = "http://127.0.0.1:49512/";

const releases = "https://github.com/bugdrophq/better-mac-screenshot/releases";
const tag = "v0.1.0-beta.4";
const dmg = releases + "/download/" + tag + "/BetterScreenshot.dmg";
const buttons = ["header .beta", "#top .cta", "#download .cta"];

async function checkLinks(page) {
  for (const selector of buttons) {
    const link = page.locator(selector);
    assert(await link.isVisible(), selector);
    assert.equal(await link.getAttribute("href"), dmg);
  }
  const notes = page.locator(`#download a[href="${releases}/tag/${tag}"]`);
  assert.equal(await notes.count(), 1);
  assert.equal(await notes.innerText(), "Beta 4 notes");
  assert.equal(
    await page.locator(`#download a[href="${dmg}.sha256"]`).count(),
    1,
  );
}

// Check each real destination without hitting GitHub before publication.
async function checkDownloads(page) {
  await page.route(dmg, (route) => route.fulfill({ status: 204 }));
  for (const selector of buttons) {
    const [request] = await Promise.all([
      page.waitForRequest(dmg),
      page.click(selector),
    ]);
    assert.equal(request.method(), "GET");
    assert(request.isNavigationRequest());
    assert.equal(page.url().split("#")[0], url);
  }
}

// Each section fills the area below the sticky header. Allow extra space
// for content on short screens rather than clipping it to a fixed height.
async function verifySections(page) {
  const scrolling = () =>
    page.evaluate(() => {
      const style = getComputedStyle(document.documentElement);
      return [style.scrollBehavior, style.scrollSnapType];
    });
  assert.deepEqual(await scrolling(), ["auto", "none"]);
  for (const [width, height] of [
    [1920, 1080],
    [1280, 720],
    [768, 1024],
    [390, 844],
    [390, 664],
    [320, 568],
    [844, 390],
  ]) {
    await page.setViewportSize({ width, height });
    await checkLinks(page);
    const source = page.locator(
      '#top a[href="https://github.com/bugdrophq/better-mac-screenshot"]:visible',
    );
    assert.equal(await source.count(), 1);
    assert.match(await source.innerText(), /open source/i);
    const sections = await page.evaluate(() => {
      const viewport =
        innerHeight - document.querySelector("header").offsetHeight;
      return Array.from(
        document.querySelectorAll("main > section"),
        (section) => ({
          extra: section.offsetHeight - viewport,
          overflow: section.scrollHeight - section.clientHeight,
        }),
      );
    });
    assert.equal(sections.length, 3);
    for (const { extra, overflow } of sections) {
      assert(
        extra >= 0 && overflow <= 1,
        "Section clipped at " + width + "×" + height,
      );
      if (height >= 650)
        assert(extra <= 1, "Section overshoots at " + width + "×" + height);
    }
  }

  await page.emulateMedia({ reducedMotion: "no-preference" });
  await page.reload();
  await page.evaluate(() => document.fonts.ready);
  for (const width of [1440, 390]) {
    await page.setViewportSize({ width, height: width === 390 ? 844 : 900 });
    const [behavior, snap] = await scrolling();
    assert.equal(behavior, "smooth");
    assert(snap.startsWith("y"));
    assert(!snap.includes("mandatory"));
    for (const id of ["demo", "download", "top"]) {
      await page.evaluate(
        (id) => document.getElementById(id).scrollIntoView(),
        id,
      );
      await page.waitForFunction((id) => {
        const target = document.getElementById(id);
        return (
          target.classList.contains("entering") &&
          Math.abs(
            target.getBoundingClientRect().top -
              document.querySelector("header").offsetHeight,
          ) <= 1
        );
      }, id);
    }
  }
  await page.locator("#demo").evaluate((e) => e.scrollIntoView({ behavior: "instant" }));
  await page.waitForFunction(() => {
    const film = document.querySelector("#demo-player");
    return !film.paused && film.muted && film.currentTime > 0.1;
  });
  await page.click("#demo-toggle");
  assert(await page.locator("#demo-player").evaluate(v => v.paused));
  await page.click("#film-play");
  await page.waitForFunction(() => !document.querySelector("#demo-player").paused);
  await page.emulateMedia({ reducedMotion: "reduce" });
  assert.deepEqual(await scrolling(), ["auto", "none"]);
}

async function checkHelpPages(browser, options) {
  const page = await browser.newPage({ ...options, javaScriptEnabled: false });
  const issues = [];
  page.on("request", (r) => {
    if (new URL(r.url()).origin !== new URL(url).origin) issues.push(r.url());
  });
  page.on("response", (r) => {
    if (!r.ok() && r.status() !== 304) issues.push(r.status() + " " + r.url());
  });
  for (const name of ["support", "privacy"]) {
    await page.goto(url);
    await page.locator(`footer a[href="/${name}/"]`).click();
    assert.equal(page.url(), url + name + "/");
    assert.equal(await page.locator('link[rel="canonical"]').getAttribute("href"),
      `https://better-screenshot.bugdrop.dev/${name}/`);
    assert(await page.locator('main a[href="mailto:support@bugdrop.dev"]').first().isVisible());
    assert.equal(await page.locator("h1").count(), 1);
    for (const width of [1440, 900, 768, 390, 320]) {
      await page.setViewportSize({ width, height: 800 });
      assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth),
        name + " overflow at " + width);
      assert.equal(await page.locator("h1 em").evaluate((el) => getComputedStyle(el).display), "inline");
    }
    if (name === "support") {
      const redact = page.locator("details").filter({ hasText: "permanently hide" });
      await redact.locator("summary").click();
      assert.match((await redact.innerText()).replace(/\s+/g, " "), /choose Save\. Confirm with Save & Redact/);
      const sharing = page.locator("details").filter({ hasText: "share screenshots with comments" });
      await sharing.locator("summary").click();
      assert.match((await sharing.innerText()).replace(/\s+/g, " "), /Export PNG….*Include comments.*Copy PNG.*Save PNG…/);
      const summary = page.locator("#permissions summary");
      await summary.focus();
      await page.keyboard.press("Enter");
      assert(await page.locator("#permissions p").first().isVisible());
      await page.keyboard.press("Enter");
      assert(!(await page.locator("#permissions p").first().isVisible()));
    } else {
      assert.equal(await page.locator("time").getAttribute("datetime"), "2026-12-29");
      assert.match(await page.locator("article").innerText(), /Google Workspace/);
      assert.match(await page.locator("#website + p").innerText(), /Cloudflare/);
      const policy = await page.locator("article #support + p").innerText();
      assert.equal(
        policy.replace(/\s+/g, " ").trim(),
        "We use the information you send to support to respond to your request. " +
          "We delete support emails and attachments when your issue is resolved. " +
          "To request earlier deletion, email support@bugdrop.dev.",
      );
      for (const link of await page.locator("aside a").all()) {
        const anchor = await link.getAttribute("href");
        assert.equal(await page.locator(anchor).count(), 1);
        await link.click();
        assert.equal(new URL(page.url()).hash, anchor);
      }
    }
    await page.locator("header .sibling").click();
    assert.equal(page.url(), url + (name === "privacy" ? "support/" : "privacy/"));
    await page.locator("header .brand").click();
    assert.equal(page.url(), url);
  }
  assert.deepEqual(issues, []);
  await page.close();
}

async function verify(browser) {
  const options = {
    colorScheme: "light",
    reducedMotion: "reduce",
    hasTouch: true,
    viewport: { width: 1440, height: 900 },
  };
  await checkHelpPages(browser, options);
  const page = await browser.newPage(options);
  page.setDefaultTimeout(4500);
  const issues = [];
  page.on("pageerror", (e) => issues.push(e.message));
  page.on("response", (r) => {
    // WebKit can surface a successful cache revalidation as HTTP 304.
    const local = new URL(r.url()).origin === new URL(url).origin;
    if (!local || (!r.ok() && r.status() !== 304)) {
      issues.push(r.status() + " " + r.url());
    }
  });
  await page.goto(url);
  await page.locator("#features .cycle").waitFor();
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
  const license = await page
    .locator('footer a[href="LICENSE.txt"]')
    .getAttribute("href");
  const notice = await page.request.get(new URL(license, url).href);
  assert.equal(
    await notice.text(),
    fs.readFileSync(__dirname + "/../LICENSE", "utf8"),
  );
  assert.equal(
    await page.locator('footer a[href="https://bugdrop.dev/"]').count(),
    1,
  );
  assert(await page.locator("#demo-player").evaluate((v) => v.paused));
  assert.equal(await page.locator("#features video").count(), 0);
  assert(!await page.evaluate(() => performance.getEntriesByType("resource")
    .some((entry) => entry.name.endsWith("RIVER-V4-web.mp4"))));
  await verifySections(page);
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
      if (key === "annotate") {
        const caption = await page.locator("#caption").innerText();
        assert.match(caption, /permanently redact private details/i);
        assert.equal(await page.locator(".gallery p").innerText(), caption);
        const editor = page.locator(".gallery .annotate");
        assert.match(await editor.getAttribute("alt"), /blacked-out email address/i);
        assert.deepEqual(
          await editor.evaluate((i) => [i.naturalWidth, i.naturalHeight]),
          [1520, 1048],
        );
        for (const selector of ["#caption", ".gallery p"]) {
          assert(
            await page.locator(selector).evaluate(
              (p) => p.scrollHeight <= p.clientHeight + 1 && p.scrollWidth <= p.clientWidth + 1,
            ),
            "Clipped annotation caption at " + width,
          );
        }
      }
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
    await page.click("[data-slide=capture]");
    await page.click("#hero-scene .zoom");
    await page.locator(".gallery .capture").waitFor();
    await page.click(".close");
    await page.click("#top [data-watch]");
    await page.locator("dialog video[controls][playsinline]").waitFor();
    assert(await page.locator("#demo-player").evaluate((v) => v.paused));
    await page.keyboard.press("Escape");
    await page.locator("dialog video").waitFor({ state: "detached" });
    assert(await page.locator("#top [data-watch]:focus").count());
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
  await page.locator("[data-slide=capture]").scrollIntoViewIfNeeded();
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
  await checkDownloads(page);
  await page.close();

  const fallback = await browser.newPage({
    ...options,
    javaScriptEnabled: false,
  });
  await fallback.goto(url);
  await checkLinks(fallback);
  await checkDownloads(fallback);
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
  await Promise.all([chromium, webkit].map(async (engine) => {
    const browser = await engine.launch({ headless: true });
    try {
      await verify(browser);
      console.log(engine.name(), browser.version(), "passed");
    } finally {
      await browser.close();
    }
  }));
})();

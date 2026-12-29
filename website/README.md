# Better Screenshot landing page

Serve `website/public/` as static files. No build, app credentials, analytics or external scripts are required.
The canonical URL and social metadata use `https://better-screenshot.bugdrop.dev/`.
Adding these files does not configure DNS, hosting or release distribution.

## Preview and check

From `website/`, run this loopback-only preview.

```sh
ruby -rwebrick -e 'WEBrick::HTTPServer.new(BindAddress: "127.0.0.1", Port: 49512, DocumentRoot: File.expand_path("public"), MimeTypes: WEBrick::HTTPUtils::DefaultMimeTypes.merge("mp4"=>"video/mp4","webp"=>"image/webp")).start'
```

Visit [the local site](http://127.0.0.1:49512/). In a second terminal with Node and
Playwright available, run `node check.cjs`. The check uses headless Chromium and WebKit.
If needed, install the test dependencies in a disposable directory.

```sh
qa=$(mktemp -d)
npm install --prefix "$qa" playwright@1.62.1
"$qa/node_modules/.bin/playwright" install chromium webkit
NODE_PATH="$qa/node_modules" node check.cjs
```

The check covers resizing, keyboard navigation, zoom, comment views, autoplay, reduced motion,
a no-JavaScript fallback and downloaded bytes. Also swipe the gallery on a phone, check both
orientations and read the PDF and Markdown examples before publishing.

## Content and launch

- The navigation, hero and closing section link to the same versioned beta DMG. The
  feature tour remains a secondary action. Update all three URLs, the release notes link,
  the checksum link, the visible beta number and the test version together.
- Hold deployment until the GitHub prerelease is public. The browser suite intercepts
  installer requests locally. Before deployment, download the DMG and checksum anonymously,
  match both to the approved draft and confirm the release notes and minimum macOS version.
  After deployment, repeat from the live page. Keep the previous site available for rollback.
  The stable `latest` URL does not select a prerelease.
- The six-step hero carousel advances every four seconds. Selecting a feature or
  swiping pauses rotation. Use the playback button to resume. The silent V4
  walkthrough plays inline when 75% visible, and stops after one pass. Reduced
  motion starts both paused. Watch demo also opens the video in a dialog.
  Serve MP4s with byte-range support for seeking and Safari playback.
- Keep the V4 poster, walkthrough and inline thumbnail with the release.
- Keep the visible report, PDF pages, ZIP and Markdown text in sync. The ZIP contains a
  Markdown file with two relative PNG links. Test the extracted folder offline.
- The gallery uses fictional RIVER data and lossless WebP. Annotate shows a Light mode
  editor render from `1821216` with a pending redaction, an arrow and a box. The other
  images use beta.3 sources at `1a892b2` and sample exports. Capture uses
  the app overlay over a simulated browser. Share combines the shelf and two report pages.
  The logo uses the app icon artwork. Space Grotesk is bundled with its OFL license.
- The sharing image is a 1200 × 630 rendering of the headline and Annotate view. Refresh it
  with the page if that copy or the editor changes.

## Support and privacy

Serve the public directory at the site root. Check `/support/` and `/privacy/` with
the browser suite above. Both pages use local assets and work without JavaScript.
Keep both paths stable for the Mac app’s Help menu.

The privacy policy includes an effective date and describes support email
forwarding, mailbox deletion and website hosting. Keep the policy and tests
in sync when these practices change. At issue resolution, delete messages
and attachments together. Verify the live URLs and contact links after a
deployment. Preserve the existing video range handler when updating assets.

const $ = (selector) => document.querySelector(selector);
const template = (id) => document.getElementById(id).content.cloneNode(true);
const carousel = $("#features");
const choices = [...carousel.querySelectorAll("[data-slide]")];
const stage = $("#hero-scene");
const dialog = $("#modal");
const cycle = $(".cycle");
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
// Keep content visible before JS runs and on direct links to a section.
// Replay the entrance only after the section has left the viewport entirely.

const entrances = new IntersectionObserver(
  (entries) => {
    for (const entry of entries) {
      if (!entry.isIntersecting) {
        entry.target.classList.remove("entering");
      } else if (entry.intersectionRatio >= 0.06 && !reduced.matches) {
        entry.target.classList.add("entering");
      }
    }
  },
  { threshold: [0, 0.06] },
);
document
  .querySelectorAll("main > section")
  .forEach((section) => entrances.observe(section));

let current = 0;
let playing = !reduced.matches;
let visible = false;
let hovering = false;
let timer;

function syncPlayback() {
  clearTimeout(timer);
  const active =
    playing && visible && !hovering && !document.hidden && !dialog.open;
  carousel.classList.toggle("cycling", active);
  cycle.replaceChildren(template(playing ? "pause" : "play"));
  cycle.setAttribute(
    "aria-label",
    playing ? "Pause slideshow" : "Play slideshow",
  );
  $("#caption").setAttribute("aria-live", playing ? "off" : "polite");
  if (active) timer = setTimeout(() => select(current + 1, true), 5000);
}

function pause() {
  playing = false;
  syncPlayback();
}

function select(next, automatic = false) {
  current = (next + choices.length) % choices.length;
  if (!automatic) playing = false;
  const target = choices[current];
  const name = target.textContent.trim();
  const key = target.dataset.slide;
  const slide = document.getElementById("slide-" + key);
  const caption = slide.dataset.caption;
  choices.forEach((button) =>
    button.setAttribute("aria-pressed", button === target),
  );
  $(".scene").replaceChildren(slide.content.cloneNode(true));
  $(".zoom").setAttribute("aria-label", "Enlarge " + name + " example");
  $("#caption").textContent = caption;
  if ($(".gallery")) {
    $("#mt").textContent = current + 1 + " / " + choices.length + " · " + name;
    // Keep keyboard focus inside the gallery when the sidebar button disappears.
    const toggle = $(".cardlink");
    if (key !== "card" && document.activeElement === toggle) {
      $("#size").focus({ preventScroll: true });
    }
    toggle.hidden = key !== "card";
    showDetail(false);
  }
  syncPlayback();
}

function magnify(big) {
  const box = $(".detail");
  box.classList.toggle("big", big);
  $("#size").setAttribute("aria-pressed", big);
  $("#size").textContent = big ? "Fit" : "2×";
  box.scrollTo(
    (box.scrollWidth - box.clientWidth) / 2,
    (box.scrollHeight - box.clientHeight) / 2,
  );
}

function showDetail(sidebar) {
  $(".gallery .stage").replaceChildren(
    sidebar
      ? template("sidebar")
      : $(".scene").firstElementChild.cloneNode(true),
  );
  $(".gallery p").textContent = sidebar
    ? "Edit each note beside its numbered pin."
    : $("#caption").textContent;
  $(".cardlink").textContent = sidebar
    ? "View exported Feedback Card →"
    : "See the editor sidebar →";
  magnify(false);
}

function show(id, title) {
  pause();
  $("#content").replaceChildren(template(id));
  $("#mt").textContent = title;
  if (!dialog.open) dialog.showModal();
  dialog.scrollTop = 0;
  $(".close").focus({ preventScroll: true });
}

function enlarge(index) {
  show("gallery", "Better Screenshot");
  select(index);
}

dialog.addEventListener("close", () => $("#content").replaceChildren());
$(".close").onclick = () => dialog.close();
dialog.onclick = (e) => {
  if (e.target !== dialog) return;
  const rect = dialog.getBoundingClientRect();
  if (
    e.clientX < rect.left ||
    e.clientX > rect.right ||
    e.clientY < rect.top ||
    e.clientY > rect.bottom
  )
    dialog.close();
};

cycle.onclick = () => {
  playing = !playing;
  syncPlayback();
};
choices.forEach((button, i) => (button.onclick = () => select(i)));
carousel.addEventListener("focusin", (e) => {
  if (e.target !== cycle) pause();
});
stage.addEventListener("pointerenter", (e) => {
  if (e.pointerType === "mouse") {
    hovering = true;
    syncPlayback();
  }
});
stage.addEventListener("pointerleave", () => {
  hovering = false;
  syncPlayback();
});
document.addEventListener("visibilitychange", syncPlayback);
reduced.addEventListener("change", () => {
  if (reduced.matches) pause();
});
new IntersectionObserver(
  ([entry]) => {
    visible = entry.isIntersecting;
    syncPlayback();
  },
  { threshold: 0.25 },
).observe(stage);

document.addEventListener("keydown", (e) => {
  if (
    !e.target.closest("#features,dialog:has(.gallery)") ||
    e.metaKey ||
    e.altKey ||
    e.ctrlKey
  )
    return;
  if (e.key !== "ArrowRight" && e.key !== "ArrowLeft") return;
  e.preventDefault();
  const focused = choices.indexOf(e.target);
  const start = focused === -1 ? current : focused;
  select(start + (e.key === "ArrowRight" ? 1 : -1));
  if (e.target.closest(".steps")) choices[current].focus();
});

// Leave vertical scrolling and native pinch-to-zoom to the browser.
let touch,
  swipeEnd = 0;
document.addEventListener(
  "touchstart",
  (e) => {
    touch =
      e.touches.length === 1 &&
      e.target.closest(".stage") &&
      !e.target.closest(".big")
        ? e.touches[0]
        : null;
    if (touch) pause();
  },
  { passive: true },
);
document.addEventListener("touchcancel", () => {
  touch = null;
});
document.addEventListener(
  "touchend",
  (e) => {
    if (!touch) return;
    const dx = e.changedTouches[0].clientX - touch.clientX;
    const dy = e.changedTouches[0].clientY - touch.clientY;
    touch = null;
    if (Math.abs(dx) > 38 && Math.abs(dx) > 1.4 * Math.abs(dy)) {
      swipeEnd = Date.now();
      select(current + (dx < 0 ? 1 : -1));
    }
  },
  { passive: true },
);

document.addEventListener("click", (e) => {
  if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
  const target = e.target;
  if (target.closest("[data-move]"))
    return select(current + Number(target.closest("[data-move]").dataset.move));
  if (target.closest(".stage") && Date.now() - swipeEnd < 350) return;
  if (target.closest("#hero-scene")) return enlarge(current);
  if (target.closest("#size,.detail .stage")) return magnify(!$(".detail.big"));
  if (target.closest(".cardlink")) return showDetail(!$(".gallery .sidebar"));
  if (!target.closest("#tour,#poster,[data-report],#agent")) return;
  e.preventDefault();
  if (target.closest("#tour")) return enlarge(0);
  if (target.closest("#poster"))
    return enlarge(choices.findIndex((b) => b.dataset.slide === "card"));
  if (target.closest("[data-report]")) return show("pdf", "Checkout · 2 pages");
  show("markdown", "One folder. One prompt.");
});

const formats = [...document.querySelectorAll("[data-format]")];
function setFormat(active) {
  formats.forEach((button) =>
    button.setAttribute("aria-pressed", button === active),
  );
  document.querySelectorAll("[data-example]").forEach((item) => {
    item.hidden = item.dataset.example !== active.dataset.format;
  });
}
formats.forEach((button) => (button.onclick = () => setFormat(button)));
setFormat(formats[0]);
document.documentElement.classList.add("ready");
syncPlayback();

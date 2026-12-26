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
let timer;
let generation = 0;
const scene = $(".scene");
const interval = 4000;
carousel.style.setProperty("--track", interval + "ms");

function syncPlayback() {
  clearTimeout(timer);
  const active = playing && visible && !document.hidden && !dialog.open;
  carousel.classList.toggle("cycling", active);
  cycle.replaceChildren(template(playing ? "pause" : "play"));
  cycle.setAttribute("aria-label", playing ? "Pause slideshow" : "Play slideshow");
  $("#caption").setAttribute("aria-live", playing ? "off" : "polite");
  if (active) timer = setTimeout(() => select(current + 1, true), interval);
  syncDemo();
}

// Keep the old screenshot visible until the incoming one has decoded.
function renderSlide(slide, direction) {
  const token = ++generation;
  const incoming = slide.content.firstElementChild.cloneNode(true);
  const outgoing = scene.firstElementChild;
  scene.replaceChildren(outgoing);
  outgoing.getAnimations().forEach(a => a.cancel());
  outgoing.removeAttribute("aria-hidden");
  const images = [...incoming.querySelectorAll("img")];
  for (const image of images) image.loading = "eager";
  if (reduced.matches || dialog.open || !visible) {
    scene.replaceChildren(incoming);
    return;
  }
  incoming.style.visibility = "hidden";
  scene.prepend(incoming);
  Promise.allSettled(images.map(i => i.decode())).then(() => {
    if (token !== generation) return;
    incoming.style.visibility = "";
    outgoing.setAttribute("aria-hidden", "true");
    const options = { duration: 540, easing: "cubic-bezier(.4,0,.2,1)", fill: "both" };
    const shift = x => ({ transform: "translate3d(" + x + "%,0,0)" });
    outgoing.animate([shift(0), shift(-100 * direction)], options);
    const motion = incoming.animate([shift(100 * direction), shift(0)], options);
    motion.onfinish = () => {
      if (token !== generation) return;
      outgoing.remove();
      motion.cancel();
    };
  });
}

function pause() {
  playing = false;
  syncPlayback();
}

function select(next, automatic = false) {
  const previous = current;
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
  if (previous !== current) renderSlide(slide, next < previous ? -1 : 1);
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
  if (id === "gallery") pause();
  $("#content").replaceChildren(template(id));
  $("#mt").textContent = title;
  if (!dialog.open) dialog.showModal();
  syncPlayback();
  dialog.scrollTop = 0;
  $(".close").focus({ preventScroll: true });
}

function enlarge(index) {
  show("gallery", "Better Screenshot");
  select(index);
}

function watch(trigger) {
  // WebKit does not always focus a link on pointer activation.
  trigger.focus({ preventScroll: true });
  show("walkthrough", "Better Screenshot · 35s");
  const film = $("#content video");
  film.addEventListener("error", () => {
    film.nextElementSibling.hidden = false;
  });
  // Native controls remain available when the browser blocks playback.
  film.play().catch(() => {});
}

dialog.addEventListener("close", () => {
  $("#content video")?.pause();
  $("#content").replaceChildren();
  syncPlayback();
});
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
document.addEventListener("visibilitychange", syncPlayback);
reduced.addEventListener("change", () => {
  if (reduced.matches) {
    pause();
    allowDemo = false;
    demo.pause();
  }
});
new IntersectionObserver(
  ([entry]) => {
    const inView = entry.intersectionRatio >= 0.5;
    if (visible === inView) return;
    visible = inView;
    syncPlayback();
  },
  { threshold: 0.5 },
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
  if (!target.closest("[data-watch],[data-report],#agent")) return;
  e.preventDefault();
  const trigger = target.closest("[data-watch]");
  if (trigger) return watch(trigger);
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
// Autoplay only when the film is in view. Preserve a deliberate pause or finish.
const demo = $("#demo-player");
const toggle = $("#demo-toggle");
let allowDemo = !reduced.matches;
let filmVisible = false;
let autoPaused = false;
let attempted = false;
demo.muted = true;

const seek = $("#film-seek");
const mini = $("#film-play");
const expand = $("#film-expand");
const time = $("#film-time");
function clock(seconds) {
  return "0:" + String(Math.floor(seconds)).padStart(2, "0");
}
function updatePosition() {
  const duration = demo.duration || 34.8;
  const elapsed = demo.ended ? Math.round(duration) : demo.currentTime;
  seek.max = duration;
  seek.value = demo.currentTime;
  const text = clock(elapsed) + " / " + clock(Math.round(duration));
  time.textContent = text;
  seek.setAttribute("aria-valuetext", text);
  seek.style.setProperty("--progress", (100 * demo.currentTime / duration) + "%");
}
seek.addEventListener("input", () => {
  const value = +seek.value;
  if (!demo.readyState) {
    demo.addEventListener("loadedmetadata", () => { demo.currentTime = value; }, {once:true});
    demo.load();
  } else demo.currentTime = value;
});
for (const event of ["timeupdate", "loadedmetadata", "ended"]) {
  demo.addEventListener(event, updatePosition);
}
mini.onclick = () => toggle.click();
demo.onclick = () => {
  if (!demo.controls) toggle.click();
};
demo.controls = false;
function exitNative() {
  if (document.fullscreenElement !== demo && !demo.webkitDisplayingFullscreen)
    demo.controls = false;
}
document.addEventListener("fullscreenchange", exitNative);
demo.addEventListener("webkitendfullscreen", () => { demo.controls = false; });
expand.onclick = async () => {
  demo.controls = true;
  try {
    if (demo.webkitEnterFullscreen) {
      if (demo.readyState < 1) await demo.play();
      demo.webkitEnterFullscreen();
    } else {
      await demo.requestFullscreen();
    }
  } catch {
    demo.controls = false;
    const position = demo.currentTime;
    watch(expand);
    $("#content video").currentTime = position;
  }
};
updatePosition();

function updateDemoButton() {
  const label = demo.ended ? "Replay demo" : !demo.paused ? "Pause demo" :
    demo.currentTime > 0 ? "Resume demo" : "Play demo · 35s";
  mini.replaceChildren(template(demo.paused ? "play" : "pause"));
  mini.setAttribute("aria-label",label);
  toggle.replaceChildren(template(demo.paused ? "play" : "pause"), label);
}
function startDemo() {
  attempted = true;
  autoPaused = false;
  demo.play().catch(() => {
    if (demo.paused) updateDemoButton();
  });
}
function syncDemo() {
  if (!filmVisible || document.hidden || dialog.open) {
    if (!demo.paused && !demo.ended) {
      autoPaused = true;
      demo.pause();
    }
  } else if (allowDemo && (!attempted || autoPaused) && !demo.ended) {
    startDemo();
  }
}
toggle.onclick = () => {
  if (!demo.paused) {
    autoPaused = false;
    demo.pause();
  } else {
    if (demo.ended) demo.currentTime = 0;
    startDemo();
  }
};
demo.addEventListener("play", () => {
  attempted = true;
  autoPaused = false;
  updateDemoButton();
});
demo.addEventListener("pause", updateDemoButton);
demo.addEventListener("ended", () => {
  autoPaused = false;
  updateDemoButton();
});
demo.addEventListener("error", () => {
  toggle.textContent = "Open video";
  toggle.onclick = () => location.assign(demo.src);
});
updateDemoButton();
new IntersectionObserver(([entry]) => {
  const next = entry.intersectionRatio >= (filmVisible ? 0.3 : 0.75);
  if (filmVisible === next) return;
  filmVisible = next;
  syncDemo();
}, {threshold: [0, 0.3, 0.75], rootMargin: "-64px 0px 0px"}).observe(demo);

// Leave oversized sections free to scroll, including with larger type.
const measure = () => {
  const usable = window.innerHeight - $("header").offsetHeight;
  for (const section of document.querySelectorAll("main > section")) {
    section.classList.toggle("free-scroll", section.offsetHeight > usable + 2);
  }
};
const sizeObserver = new ResizeObserver(measure);
document.querySelectorAll("header, main > section").forEach(s => sizeObserver.observe(s));
window.addEventListener("resize", measure);
measure();

document.documentElement.classList.add("ready");
syncPlayback();

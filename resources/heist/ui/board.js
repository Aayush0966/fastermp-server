"use strict";
// The planning board. The server sends the whole view after every change.
(() => {
  const board = $("board"), photos = {}, SVG = "http://www.w3.org/2000/svg";
  let view = null, editor = null, chosen = null, drawn = "";
  const act = (op, value) => { Sound.play("pick"); post("do", { op, value }); };
  const minutes = (s) => Math.ceil(s / 60) + " min";

  function places() {
    const rows = (kind) => list(view.list).filter((p) => p.kind === kind).map((p) => el("button", {
      class: (p.id === view.place ? "on " : "") + (p.tip ? "tip" : ""), onclick: () => { Sound.play("tick"); post("open", { place: p.id }); },
    }, el("b", {}, p.name), el("span", {}, p.live ? "Being robbed right now" : p.crew ? p.crew + " is planning" : p.ready_in > 0 ? "Closed for " + minutes(p.ready_in) : p.tip ? "Cash delivery today" : "Ready")));
    const banks = rows("bank"), stores = rows("store");
    return el("nav", { "aria-label": "Places" },
      banks.length ? el("h2", {}, "Banks") : null, banks, stores.length ? el("h2", {}, "Stores") : null, stores,
      el("button", { class: "bottom", onclick: () => post("close") }, "Close (Esc)"));
  }

  const svg = (tag, props, ...children) => {
    const node = document.createElementNS(SVG, tag);
    for (const [k, v] of Object.entries(props)) node.setAttribute(k, v);
    node.append(...children);
    return node;
  };

  // A plan drawn from the marked spots, with the way the crew has chosen.
  function plan_map() {
    const spots = list(view.map), W = 1000, H = 520, box = el("div", { class: "plan-map" });
    const xs = spots.map((p) => p.x), ys = spots.map((p) => p.y);
    const wide = Math.max(12, Math.max(...xs) - Math.min(...xs)), high = Math.max(8, Math.max(...ys) - Math.min(...ys));
    const scale = Math.min((W - 260) / wide, (H - 130) / high);
    const cx = (Math.max(...xs) + Math.min(...xs)) / 2, cy = (Math.max(...ys) + Math.min(...ys)) / 2;
    const at = (p) => [W / 2 + (p.x - cx) * scale, H / 2 - (p.y - cy) * scale];
    const root = svg("svg", { viewBox: `0 0 ${W} ${H}`, role: "img", "aria-label": "Plan of " + view.name });
    const step = 5 * scale;
    if (step > 14) {
      for (let x = (W / 2) % step - step * 10; x < W + 600; x += step) root.append(svg("line", { class: "grid", x1: x, x2: x, y1: -300, y2: H + 300 }));
      for (let y = (H / 2) % step - step * 10; y < H + 300; y += step) root.append(svg("line", { class: "grid", y1: y, y2: y, x1: -600, x2: W + 600 }));
    }
    const first = (id) => spots.find((p) => p.id === id);
    const picked = (field) => (list(view[field]).find((c) => c.on) || {}).id;
    const loud = picked("approach") === "loud";
    const way = [first(picked("entry") === "back" ? "back" : "entrance"), !loud && first("alarm"), first("vault")].filter(Boolean);
    if (view.mine && way.length > 1) {
      const d = way.map((p, i) => (i ? "L" : "M") + at(p).join(" ")).join(" ");
      root.append(svg("path", { class: "path", d, pathLength: 1 }));
    }
    // Names that would sit on top of each other go to the other side.
    const taken = [];
    for (const p of spots) {
      const [x, y] = at(p), risk = p.id === "guards" || p.id === "cameras";
      root.append(svg("circle", { class: "spot" + (p.id === "vault" ? " goal" : risk ? " risk" : ""), cx: x, cy: y, r: p.id === "vault" ? 10 : risk ? 6 : 7 }));
      const width = p.name.length * 8, tries = [[14, 5, "start"], [-14, 5, "end"], [0, -16, "middle"], [0, 26, "middle"]];
      const spot = tries.find(([dx, dy, side]) => {
        const left = x + dx - (side === "end" ? width : side === "middle" ? width / 2 : 0), top = y + dy;
        return !taken.some((t) => left < t[0] + t[2] && left + width > t[0] && Math.abs(top - t[1]) < 17)
          && !spots.some((o) => { const [ox, oy] = at(o); return o !== p && ox > left - 8 && ox < left + width + 8 && Math.abs(oy - top + 5) < 13; });
      });
      if (!spot) continue;
      const [dx, dy, side] = spot, left = x + dx - (side === "end" ? width : side === "middle" ? width / 2 : 0);
      taken.push([left, y + dy, width]);
      root.append(svg("text", { x: x + dx, y: y + dy, "text-anchor": side }, p.name));
    }
    box.append(root);
    if (!first("vault")) box.append(el("p", { class: "hint" }, "You only know the front door. Visit the bank and look at things from close by. What you find is drawn here."));
    return box;
  }

  function finds() {
    const facts = Object.fromEntries(list(view.facts).map((f) => [f.find, f.text]));
    return el("ul", { class: "finds" }, list(view.finds).map((f) => {
      const shot = photos[view.place + ":" + f.id];
      return el("li", { class: f.known ? "known" : "" },
        el("div", { class: "shot", style: shot ? "background-image:url(data:image/png;base64," + shot + ")" : null }, shot ? "" : f.known ? "Found" : "?"),
        el("b", {}, f.name), el("p", {}, f.known ? facts[f.id] || "" : "Not found yet"));
    }));
  }

  function pick(title, field, items) {
    const now = items.find((c) => c.on);
    return el("section", {}, el("h2", {}, title),
      el("div", { class: "pick" }, items.map((c) => el("button", {
        class: (c.on ? "on " : "") + (c.why ? "locked" : ""), "aria-pressed": String(!!c.on), title: c.why, onclick: () => act(field, c.id),
      }, c.name))), now && now.text ? el("p", { class: "why" }, now.text) : null);
  }

  function preps() {
    const items = list(view.preps), used = items.filter((p) => p.state).length;
    return el("section", {}, el("h2", {}, "Prep jobs", el("span", {}, used + " of " + view.max_preps)),
      el("div", { class: "rows" }, items.map((p) => el("button", { class: (p.state || "") + (p.why ? " locked" : ""), disabled: p.state === "done", onclick: () => act("prep", p.id) },
        el("i", { class: "box" }), el("b", {}, p.name, p.state === "todo" ? el("span", {}, " On your map") : null),
        el("p", {}, p.why || (p.state === "todo" ? p.how : p.text))))));
  }

  function crew() {
    const people = list(view.crew), me = people.find((m) => m.id === view.me) || {};
    const roles = list(view.roles);
    const now = roles.find((r) => r.id === me.role);
    return el("section", {}, el("h2", {}, "Your part"),
      el("div", { class: "pick" }, roles.map((r) => {
        const other = people.find((m) => m.role === r.id && m.id !== view.me);
        return el("button", { class: (me.role === r.id ? "on " : "") + (other ? "locked" : ""), "aria-pressed": String(me.role === r.id), title: other ? other.name + " does that" : null,
          onclick: () => act("role", me.role === r.id ? "" : r.id) }, r.name);
      })), el("p", { class: "why" }, now ? now.text : "Pick one. Each part helps the whole crew."),
      people.length > 1 ? el("div", { class: "people", style: "margin-top:0.7rem" }, people.map((m) => el("div", {}, el("span", {}, m.name + (m.leader ? ", leads" : "")),
        el("span", { class: "mute" }, (roles.find((r) => r.id === m.role) || { name: "No part yet" }).name)))) : null);
  }

  function side() {
    const foot = [], body = [];
    if (view.kind === "store") {
      body.push(el("div", { class: "nothing" }, el("p", {}, "A store needs no plan. Walk in and aim at the clerk until the till opens."),
        el("p", { class: "mute" }, "The clerk calls the police when nobody watches them, or when they feel brave.")));
      foot.push(el("button", { class: "main-button", onclick: () => post("route", { place: view.place }) }, "Set the route"));
    } else if (view.mine) {
      const drops = list(view.drops);
      body.push(pick("Approach", "approach", list(view.approach)), pick("Way in", "entry", list(view.entry)), pick("Time", "time", list(view.time)),
        drops.length > 1 ? pick("Bring the bags to", "drop", drops) : null, crew(), preps());
      foot.push(view.live ? el("button", { class: "main-button", disabled: true }, "The job is running")
        : view.leader ? el("button", { class: "main-button", onclick: () => { Sound.play("open"); post("do", { op: "go" }); } }, "Start the job")
          : el("button", { class: "main-button", disabled: true }, "The leader starts the job"),
      el("button", { class: "soft-button", onclick: () => act("leave") }, "Leave crew"));
    } else {
      body.push(el("div", { class: "nothing" },
        el("p", {}, view.busy ? "Your crew is on " + view.busy + ". Leave it to start here." : view.joinable ? "A crew is already on this bank. You can join them." : view.ready_in > 0 ? "This bank was just robbed. It opens again in " + minutes(view.ready_in) + "."
          : "Plan it first, or walk in and take it as it comes. What you prepare here changes what you can do inside."),
        el("p", { class: "mute" }, "Scouting is free: go in as a customer, look around, and it shows up on this board.")));
      if (!view.busy && view.joinable) foot.push(el("button", { class: "main-button", onclick: () => act("join", view.place) }, "Join the crew"));
      else if (!view.busy) foot.push(el("button", { class: "main-button", disabled: view.ready_in > 0, onclick: () => act("plan", view.place) }, "Plan this job"));
      foot.push(el("button", { class: "soft-button", onclick: () => post("route", { place: view.place }) }, "Set the route"));
    }
    return el("aside", { class: "choices" }, el("div", { class: "scroll" }, body), el("footer", {}, foot));
  }

  function draw() {
    const focus = document.activeElement && document.activeElement.textContent;
    const scroll = board.querySelector(".scroll") ? board.querySelector(".scroll").scrollTop : 0;
    board.className = "";
    if (view.empty) {
      board.replaceChildren(el("nav", {}, el("button", { onclick: () => post("close") }, "Close (Esc)")),
        el("section", { class: "stage" }, el("header", {}, el("h1", { class: "wide" }, "No banks yet"), el("p", { class: "summary" }, "An admin has to mark a bank first: type /heistadmin in the chat, standing at its front door."))));
    } else {
      const lead = view.kind === "store" ? "Small money, quick hands." : view.mine ? view.summary : "What do you know about this place?";
      const sign = JSON.stringify([view.place, view.map, view.mine && [view.approach, view.entry]]);
      const old = board.querySelector(".plan-map");
      const map = view.kind === "store" ? el("div") : sign === drawn && old ? old : plan_map();
      drawn = sign;
      board.replaceChildren(places(), el("section", { class: "stage" },
        el("header", {}, el("h1", { class: "wide" }, view.name), el("p", { class: "summary" }, lead)), map, view.kind === "store" ? el("div") : finds()), side());
    }
    board.hidden = false;
    if (board.querySelector(".scroll")) board.querySelector(".scroll").scrollTop = scroll;
    const again = focus && [...board.querySelectorAll("button")].find((b) => b.textContent === focus);
    if (again) again.focus({ preventScroll: true });
  }

  // Editor --------------------------------------------------------------------------
  function draw_editor() {
    const items = list(editor.list), place = items.find((p) => p.id === chosen);
    const send = (data) => { Sound.play("pick"); post("admin", data); };
    const row = (id, point) => el("tr", {}, el("td", {}, point.name),
      el("td", { class: point.needed && !point.count ? "need" : "" }, point.count ? (point.many ? point.count + " of " + point.many : "Set") : point.needed ? "Needed" : "Optional"),
      el("td", {}, el("button", { class: "soft-button", onclick: () => send({ op: "set", place: id, point: point.id }) }, point.many ? "Add here" : "Set here"),
        point.count && point.id !== "entrance" ? el("button", { class: "soft-button", onclick: () => send({ op: "clear", place: id, point: point.id }) }, "Clear") : null));
    const nav = el("nav", {}, el("h2", {}, "Places"),
      el("button", { class: chosen === null ? "on" : "", onclick: () => { chosen = null; draw_editor(); } }, el("b", {}, "Whole city"), el("span", {}, "Safehouse, prep spots, drop-offs")),
      items.map((p) => el("button", { class: p.id === chosen ? "on" : "", onclick: () => { chosen = p.id; draw_editor(); } }, el("b", {}, p.name), el("span", {}, p.busy ? "In use right now" : p.missing ? p.missing + " still needed" : "Ready"))),
      el("button", { class: "bottom", onclick: () => post("close") }, "Close (Esc)"));
    const name = el("input", { placeholder: "Name of a new place", maxlength: 28, "aria-label": "Name of a new place" });
    const make = (kind) => (e) => { e.preventDefault(); if (name.value.trim()) send({ op: "create", name: name.value, kind }); };
    board.className = "editor";
    board.replaceChildren(nav, el("section", {},
      el("header", {}, el("h1", { class: "wide" }, place ? place.name : "Whole city"),
        el("p", { class: "mute" }, place ? "Close this, walk to the spot, face the way they should look, open it again with /heistadmin and press the button." : "Prep spots are street corners where contacts wait. Three or more keep it interesting.")),
      el("div", { style: "overflow:hidden auto" }, el("table", {}, (place ? list(place.points) : list(editor.city)).map((p) => row(place ? place.id : "city", p)))),
      place ? el("footer", {}, el("button", { class: "soft-button", onclick: () => send({ op: "ready", place: place.id }) }, "Open it for robbing now"),
        el("button", { class: "soft-button", onclick: (e) => { if (e.target.dataset.sure) { chosen = null; send({ op: "delete", place: place.id }); } else { e.target.dataset.sure = "1"; e.target.textContent = "Press again to delete"; } } }, "Delete"))
        : el("form", { onsubmit: make("bank") }, name, el("button", { class: "main-button" }, "New bank here"), el("button", { class: "soft-button", type: "button", onclick: make("store") }, "New store here"))));
    board.hidden = false;
  }

  on.board = (m) => { keys = m.keys || keys; if (board.hidden) Sound.play("open"); editor = null; view = m.view; draw(); };
  on.editor = (m) => { view = null; editor = m.view; if (editor.open) chosen = editor.open === "city" ? null : editor.open; draw_editor(); };
  on.photo = (m) => { photos[m.place + ":" + m.find] = m.png; if (view && !board.hidden) draw(); };
  const close = on.close;
  on.close = () => { close(); board.hidden = true; board.replaceChildren(); view = editor = null; drawn = ""; };
})();

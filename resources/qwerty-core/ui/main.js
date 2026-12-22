"use strict";
const $ = (id) => document.getElementById(id);
const post = (name, data) => fetch("/" + name, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(data || {}) }).catch(() => {});
const STAR = "M12 1.6l3.1 6.9 7.5.8-5.6 5 1.6 7.4L12 17.9l-6.6 3.8L7 14.3l-5.6-5 7.5-.8z";

// Health, weapon and stars --------------------------------------------------------
let stars = 0, rest;
$("stars").innerHTML = Array(6).fill(`<svg viewBox="0 0 24 24"><path d="${STAR}"/></svg>`).join("");
function vitals(v) {
  $("vitals").hidden = false;
  $("health").firstElementChild.style.width = v.health + "%";
  $("health").classList.toggle("low", v.health <= 30);
  $("armour").firstElementChild.style.width = v.armour + "%";
  $("armour").style.visibility = v.armour > 0 ? "" : "hidden";
  $("weapon").classList.toggle("rest", !v.weapon);
  if (v.weapon) {
    $("weapon-name").textContent = v.weapon;
    $("rounds").textContent = v.rounds === undefined ? "" : v.rounds;
  }
  $("stars").hidden = !v.stars;
  [...$("stars").children].forEach((s, i) => { s.classList.toggle("on", i < v.stars); s.classList.toggle("new", i < v.stars && i >= stars); });
  stars = v.stars;
  // Full health and nothing in hand: nothing to show after a moment.
  clearTimeout(rest);
  $("vitals").classList.remove("rest");
  if (v.health >= 100 && !v.weapon && !v.stars) rest = setTimeout(() => $("vitals").classList.add("rest"), 4000);
}

function welcome(m) {
  $("welcome-name").textContent = m.name;
  $("welcome-server").textContent = "Welcome to " + m.server;
  $("welcome").hidden = false;
  setTimeout(() => { $("welcome").hidden = true; }, 6000);
}

// Who you are ------------------------------------------------------------------------
let people = [], now = 0, busy = false;
function look(i) {
  now = (i + people.length) % people.length;
  $("who").textContent = people[now].name;
  $("style").textContent = people[now].style;
  [...$("people").children].forEach((li, n) => li.firstElementChild.setAttribute("aria-current", String(n === now)));
  post("look", { number: now + 1 });
}
function choose() {
  if (busy) return;
  busy = true;
  post("choose", { number: now + 1 });
}
function open(m) {
  people = Array.isArray(m.characters) ? m.characters : [];
  busy = false;
  $("people").replaceChildren(...people.map((p, i) => {
    const li = document.createElement("li"), button = document.createElement("button");
    button.textContent = p.name;
    button.addEventListener("click", () => look(i));
    li.append(button);
    return li;
  }));
  $("studio").classList.toggle("plain", !m.stage);
  $("studio").hidden = false;
  $("vitals").classList.add("away");
  look(0);
  $("choose").focus();
}
$("choose").addEventListener("click", choose);
window.addEventListener("keydown", (e) => {
  if ($("studio").hidden) return;
  const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key];
  if (step) { e.preventDefault(); look(now + step); $("choose").focus(); } else if (e.key === "Escape") post("close");
});
window.addEventListener("message", (e) => {
  const m = e.data || {};
  if (m.action === "vitals") vitals(m);
  else if (m.action === "welcome") welcome(m);
  else if (m.action === "open") open(m);
  else if (m.action === "close") { $("studio").hidden = true; $("vitals").classList.remove("away"); }
});

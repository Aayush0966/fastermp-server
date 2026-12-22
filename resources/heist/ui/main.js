const hud = document.getElementById("hud");
const fields = {
  title: document.getElementById("title"),
  objective: document.getElementById("objective"),
  detail: document.getElementById("detail"),
  pot: document.getElementById("pot"),
  share: document.getElementById("share"),
  timer: document.getElementById("timer"),
  timerWrap: document.getElementById("timer-wrap"),
  crew: document.getElementById("crew"),
  you: document.getElementById("you"),
};

function text(el, value) {
  el.textContent = value == null ? "" : String(value);
}

window.addEventListener("message", (event) => {
  const data = event.data || {};
  if (data.action !== "hud") return;
  const state = data.hud || {};
  if (!state.visible) {
    hud.hidden = true;
    return;
  }
  hud.hidden = false;
  text(fields.title, state.title);
  text(fields.objective, state.objective);
  text(fields.detail, state.detail);
  text(fields.pot, state.pot || "$0");
  text(fields.share, state.share || "$0");
  text(fields.crew, state.crew);
  text(fields.you, state.you ? "You: " + state.you : "");
  if (state.timer == null) {
    fields.timerWrap.style.display = "none";
  } else {
    fields.timerWrap.style.display = "";
    const seconds = Math.max(0, Number(state.timer) || 0);
    const minutes = Math.floor(seconds / 60);
    const rest = String(seconds % 60).padStart(2, "0");
    text(fields.timer, minutes + ":" + rest);
  }
});

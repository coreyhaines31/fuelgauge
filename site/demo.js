// The homepage instrument and /demo share a sample session. Forecast words follow ForecastText.swift.
(() => {
  const HOUR = 3600e3;
  const NOW = new Date(2026, 11, 22, 14); // A sample Tuesday, 2 PM.
  const day = (d, h, m = 0) => new Date(2026, 11, d, h, m);

  const TOOLS = [
    { id: "claude", name: "Claude Code", tokens: ["1.2M tokens", "$18.40"], limits: [
      { id: "5h", label: "5-hour", used: 60, resets: day(22, 17), pace: 20, max: 30 },
      { id: "wk", label: "Weekly", used: 41, resets: day(24, 9), pace: 0.9, max: 4 },
    ] },
    { id: "codex", name: "Codex", tokens: ["640K tokens", "$9.10"], limits: [
      { id: "5h", label: "5-hour", used: 24, resets: day(22, 15, 15), pace: 8, max: 40 },
      { id: "wk", label: "Weekly", used: 71, resets: day(28, 9), pace: 0.2, max: 2 },
    ] },
    { id: "grok", name: "Grok Bot", note: "Grok Bot has one weekly limit.", limits: [
      { id: "wk", label: "Weekly", used: 69, resets: day(26, 0), pace: 0.3, max: 2 },
    ] },
    { id: "cursor", name: "Cursor", note: "On legacy Cursor plans the limit is monthly. Current plans refresh weekly.", limits: [
      { id: "mo", label: "Monthly", used: 47, resets: new Date(2027, 0, 1), pace: 0.15, max: 1 },
    ] },
  ];
  const defaults = TOOLS.map(t => t.limits.map(l => l.pace));
  const state = { tool: TOOLS[0], limit: TOOLS[0].limits[0], open: true };

  // Words, as ForecastText.swift writes them.
  const pct = v => (v > 0 && v < 1 ? "<1%" : `${Math.round(v)}%`);
  const rate = v => `${Number(v.toFixed(2))}%`;
  const sameDay = (a, b) => a.toDateString() === b.toDateString();
  const clock = d => {
    const h = d.getHours(), m = d.getMinutes();
    return `${h % 12 || 12}${m ? ":" + String(m).padStart(2, "0") : ""}${h < 12 ? "a" : "p"}`;
  };
  const time = d => {
    if (sameDay(d, NOW)) return clock(d);
    const start = new Date(NOW); start.setHours(0, 0, 0, 0);
    if ((d - start) / (24 * HOUR) < 7) return `${d.toLocaleDateString("en-US", { weekday: "short" })} ${clock(d)}`;
    return d.toLocaleDateString("en-US", { month: "short", day: "numeric" });
  };
  const duration = ms => {
    const minutes = Math.max(0, Math.round(ms / 60e3));
    if (minutes < 60) return `${minutes}m`;
    const hours = Math.floor(minutes / 60);
    if (hours < 24) return minutes % 60 ? `${hours}h ${minutes % 60}m` : `${hours}h`;
    return hours % 24 ? `${Math.floor(hours / 24)}d ${hours % 24}h` : `${hours / 24}d`;
  };
  const round5 = d => new Date(Math.round(d / 300e3) * 300e3);
  const list = names => (names.length < 3 ? names.join(" and ") : `${names.slice(0, -1).join(", ")}, and ${names.at(-1)}`);

  function forecast(l) {
    const hours = (l.resets - NOW) / HOUR;
    const left = 100 - l.used;
    const f = { budget: left / hours, left, projected: l.used + l.pace * hours };
    if (f.projected > 100) {
      const out = +NOW + (left / l.pace) * HOUR;
      f.out = round5(new Date(out));
      if (f.out >= l.resets) f.out = new Date(out);
      f.earliest = round5(new Date(+NOW + (left / (l.pace * 1.3)) * HOUR));
      const latest = round5(new Date(+NOW + (left / (l.pace * 0.75)) * HOUR));
      f.latest = latest < l.resets ? latest : null;
    }
    return f;
  }
  const sample = document.querySelector('.sample');
  if (sample) {
    const control = sample.querySelector('input');
    const limit = state.limit;
    function update() {
      limit.pace = control.valueAsNumber;
      const { out, projected } = forecast(limit);
      const reset = limit.resets;
      const when = d => clock(d).replace('p', ' PM');
      const pace = `${rate(limit.pace)} per hour`;
      sample.querySelector('output').textContent = pace;
      control.setAttribute('aria-valuetext', pace);
      sample.classList.toggle('safe', !out);
      sample.querySelector('.prediction strong').textContent = out
        ? `Runs out around ${when(out)}` : `Makes it to ${when(reset)}`;
      sample.querySelector('.prediction span').textContent = out
        ? `${duration(reset - out)} before the ${when(reset)} reset` : `${pct(100 - projected)} left at reset`;
      sample.style.setProperty('--coverage', `${100 * ((out || reset) - NOW) / (reset - NOW)}%`);
    }
    sample.querySelector('.adjust').hidden = false;
    control.addEventListener('input', update);
    update();
    return;
  }

  const root = document.getElementById("demo");
  function headline(l, f) {
    if (f.out) return `Runs out around ${time(f.out)}, ${duration(l.resets - f.out)} early`;
    if (f.projected >= 99.5) return "Makes it to reset, just";
    if (f.projected < 1) return "Makes it to reset";
    return `Makes it to reset, about ${pct(f.projected)} by then`;
  }
  function paceLine(l, f) {
    const using = l.pace === 0 ? `Not used in the last ${l.id === "5h" ? "hour" : "day"}.` : `Using ${rate(l.pace)} an hour.`;
    if (f.budget >= f.left) return `${using} ${pct(f.left)} left for the ${duration(l.resets - NOW)} until the reset.`;
    return `${using} You can use up to ${rate(Math.floor(f.budget * 100) / 100)} an hour and still make it.`;
  }
  function range(f) {
    if (!f.out) return null;
    if (!f.latest) return `As early as ${time(f.earliest)}, or not before reset if you slow down.`;
    return f.latest - f.earliest >= 10 * 60e3 ? `Between ${time(f.earliest)} and ${time(f.latest)} at your recent pace.` : null;
  }

  // Usage over time: the recent climb at this pace, then the forecast to the run-out point or the reset.
  function chart(tool, l, f) {
    const span = l.resets - NOW, t0 = +NOW - span;
    const x = t => ((t - t0) / (2 * span)) * 286;
    const y = v => 66 - Math.min(100, v) * 0.58;
    const at = i => Math.max(0, l.used - l.pace * ((span * (6 - i)) / 6 / HOUR));
    let steps = `M0 ${y(at(0)).toFixed(1)}`;
    for (let i = 1; i <= 6; i++) steps += `H${x(t0 + (span * i) / 6).toFixed(1)}V${y(at(i)).toFixed(1)}`;
    const endT = f.out ? +f.out : +l.resets, endV = f.out ? 100 : f.projected;
    const ex = x(endT).toFixed(1), ey = y(endV).toFixed(1), color = f.out ? "var(--ca)" : "var(--fill)";
    const font = 'font-family="-apple-system, system-ui, sans-serif" font-size="8.5"';
    const outLabel = f.out && x(endT) < 218 && x(endT) > 182
      ? `<text x="${ex}" y="75" text-anchor="middle" ${font} font-weight="600" fill="var(--ca)">Out ~${clock(f.out)}</text>` : "";
    return `<div class="chart"><svg viewBox="0 0 300 78" role="img" aria-label="${tool.name} ${l.label.toLowerCase()} usage over time">`
      + `<line x1="0" y1="8" x2="300" y2="8" stroke="var(--sub)" stroke-width=".7" stroke-dasharray="2 3"></line>`
      + `<text x="2" y="6" ${font} fill="var(--sub)">100%</text>`
      + `<path d="${steps}" fill="none" stroke="var(--fill)" stroke-width="1.6"></path>`
      + `<line x1="143" y1="4" x2="143" y2="66" stroke="var(--sub)" stroke-width=".7" stroke-dasharray="2 2"></line>`
      + `<path d="M143 ${y(l.used).toFixed(1)}L${ex} ${ey}" fill="none" stroke="${color}" stroke-width="1.6" stroke-dasharray="4 3"></path>`
      + (f.out ? `<circle cx="${ex}" cy="${ey}" r="3" fill="var(--ca)"></circle>` : "")
      + `<line x1="286" y1="4" x2="286" y2="66" stroke="var(--sub)" stroke-width=".7" stroke-dasharray="2 2"></line>`
      + `<text x="143" y="75" text-anchor="middle" ${font} fill="var(--sub)">Now</text>${outLabel}`
      + `<text x="298" y="75" text-anchor="end" ${font} fill="var(--sub)">Reset ${clock(l.resets)}</text></svg></div>`;
  }

  const mark = tool => document.getElementById(`mark-${tool.id}`).innerHTML;
  const tape = (l, f) => {
    const ahead = Math.max(0, Math.min(100 - l.used, f.projected - l.used));
    return `<div class="tp"><span class="tape ${f.out ? "ca" : ""}"><span style="width:${l.used}%"></span>`
      + `<i style="left:${l.used}%;width:${ahead.toFixed(1)}%"></i></span></div>`;
  };
  const chevron = '<svg viewBox="0 0 12 12"><path d="M4.2 2.4 8 6l-3.8 3.6" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"></path></svg>';

  function limitHTML(tool, l) {
    const f = forecast(l);
    const words = headline(l, f);
    if (l !== state.limit) {
      return `<button type="button" class="row noico demo-hit" data-pick="${tool.id}:${l.id}" aria-label="Show ${tool.name} ${l.label.toLowerCase()}">`
        + `<span class="nm">${l.label}</span><span class="vl">${pct(l.used)}</span>`
        + `<span class="sb">${words} · resets ${time(l.resets)}</span></button>${tape(l, f)}`;
    }
    const lines = [`${pct(l.used)} used · resets ${time(l.resets)} (in ${duration(l.resets - NOW)})`, paceLine(l, f), range(f)]
      .filter(Boolean).map(t => `<p class="ln">${t}</p>`).join("");
    return `<div class="disc${state.open ? " open" : ""}"><button type="button" class="dh demo-hit" data-toggle aria-expanded="${state.open}">`
      + `<span class="tw" aria-hidden="true">${chevron}</span>`
      + `<span class="dt"><b>${l.label} · ${f.out ? `<span class="hotc">${words}</span>` : words}</b></span>`
      + `<span class="dr">${pct(l.used)}</span></button>`
      + (state.open ? `<div class="db">${tape(l, f)}${lines}${chart(tool, l, f)}</div>` : "") + "</div>";
  }

  function toolHTML(tool) {
    let out = `<div class="sect"><span>${mark(tool)}${tool.name}</span><span></span></div>`;
    out += tool.limits.map(l => limitHTML(tool, l)).join("");
    if (tool === state.tool && tool.tokens) {
      out += `<div class="row noico"><span class="nm">Today · This Mac</span><span class="vl">${tool.tokens[0]}<small>${tool.tokens[1]}</small></span>`
        + `<span class="sb">Estimated API cost · USD</span></div>`;
    }
    return out;
  }

  // The panel's own links and buttons say what they'd do in the app.
  const SAYS = {
    details: "In the app, Forecast details opens a window with each limit's readings, pace, and forecast history.",
    updates: "In the app, this checks GitHub for a new version and installs it for you.",
    settings: "In the app, Settings is where you pick tools, alerts, accounts, and the menu bar style.",
    quit: "This is a web demo, so there's nothing to quit. Download the app to watch your real limits.",
  };

  const meterNeedle = root.querySelector('[data-demo-pop] line[x1="156"][y1="142"]');
  if (meterNeedle) {
    meterNeedle.setAttribute("x2", "156");
    meterNeedle.setAttribute("y2", "15");
    meterNeedle.classList.add("demo-needle");
  }
  const meterLabel = root.querySelector('[data-demo-pop] .fas svg');
  const body = root.querySelector("[data-demo-body]");
  const toast = root.querySelector("[data-demo-toast]");
  const toolButtons = root.querySelector('[data-ctl="tool"]');
  const windowButtons = root.querySelector('[data-ctl="window"]');
  const note = root.querySelector("[data-demo-note]");
  const slider = root.querySelector("#demo-pace");
  const paceOut = root.querySelector("[data-demo-pace]");
  const readout = root.querySelector("[data-demo-readout]");

  toolButtons.innerHTML = TOOLS.map(t => `<button type="button" data-tool="${t.id}">${mark(t)}${t.name}</button>`).join("");

  function render() {
    const all = TOOLS.flatMap(t => t.limits.map(l => ({ t, l, f: forecast(l) })));
    const short = all.filter(a => a.f.out).sort((a, b) => a.f.out - b.f.out);
    const urgent = short[0] || all.reduce((a, b) => (b.l.used > a.l.used ? b : a));

    // Meter: fuel left in the most urgent limit. The needle sweeps 88 degrees, empty on the left.
    const left = 100 - urgent.l.used;
    if (meterNeedle) meterNeedle.style.transform = `rotate(${(-44 + 0.88 * left).toFixed(2)}deg)`;
    if (meterLabel) meterLabel.setAttribute("aria-label", `Fuel meter, ${Math.round(left)} percent left on the most urgent limit`);
    root.querySelector("[data-demo-lo]").textContent = `Most urgent · ${urgent.l.label}`;
    root.querySelector("[data-demo-ls]").textContent = urgent.t.name;

    let verdict;
    if (short.length) {
      const first = short[0];
      const when = sameDay(first.f.out, NOW) ? `today at ${clock(first.f.out)}` : time(first.f.out);
      const fine = TOOLS.filter(t => !short.some(s => s.t === t)).map(t => t.name);
      const more = short.length > 1 ? `${short.length - 1} more running short. ` : "";
      verdict = `<span class="led-l ca">Running short</span><b>${first.t.name} runs out ${when}</b>`
        + `<p>${more}${fine.length ? `${list(fine)} make${fine.length === 1 ? "s" : ""} it to reset.` : ""}</p>`;
    } else {
      verdict = '<span class="led-l go">Makes it</span><b>Everything makes it to reset</b><p>Every limit lasts until it resets at this pace.</p>';
    }

    body.innerHTML = `<div class="verdict">${verdict}</div>`
      + [state.tool, ...TOOLS.filter(t => t !== state.tool)].map(toolHTML).join("")
      + '<div class="lk"><button type="button" class="demo-hit" data-say="details">Forecast details</button>'
      + '<button type="button" class="demo-hit" data-say="updates">Check for Updates…</button></div>'
      + '<div class="pf"><button type="button" class="demo-hit" data-say="settings">Settings… <span class="kbd">⌘,</span></button>'
      + '<button type="button" class="demo-hit" data-say="quit">Quit Fuel Gauge <span class="kbd">⌘Q</span></button></div>';

    toolButtons.querySelectorAll("button").forEach(b => b.setAttribute("aria-pressed", b.dataset.tool === state.tool.id));
    const windows = state.tool.limits.some(l => l.id === "5h") ? state.tool.limits : [{ id: "5h", label: "5-hour", none: true }, ...state.tool.limits];
    windowButtons.innerHTML = windows.map(l => `<button type="button" data-window="${l.id}"${l.none ? " disabled" : ""} aria-pressed="${l === state.limit}">${l.label}</button>`).join("");
    note.textContent = state.tool.note || "";
    note.hidden = !state.tool.note;

    const l = state.limit, f = forecast(l);
    slider.max = l.max;
    slider.step = l.max >= 10 ? 0.1 : 0.01;
    slider.value = l.pace;
    paceOut.textContent = `${rate(l.pace)} an hour`;
    slider.setAttribute("aria-valuetext", `Using ${rate(l.pace)} an hour`);
    readout.innerHTML = `${state.tool.name} · ${pct(l.used)} used · Resets ${time(l.resets)}<br><span class="${f.out ? "short" : "ok"}">${headline(l, f)}</span>`;
  }

  function pick(tool, limit) {
    state.tool = tool;
    state.limit = limit || tool.limits[0];
    state.open = true;
    toast.hidden = true;
    render();
  }

  toolButtons.addEventListener("click", e => {
    const b = e.target.closest("[data-tool]");
    if (b) pick(TOOLS.find(t => t.id === b.dataset.tool));
  });
  windowButtons.addEventListener("click", e => {
    const b = e.target.closest("[data-window]");
    if (b && !b.disabled) {
      pick(state.tool, state.tool.limits.find(l => l.id === b.dataset.window));
      windowButtons.querySelector('[aria-pressed="true"]').focus();
    }
  });
  slider.addEventListener("input", () => {
    state.limit.pace = Number(slider.value);
    render();
  });
  root.querySelector("[data-demo-reset]").addEventListener("click", () => {
    TOOLS.forEach((t, i) => t.limits.forEach((l, j) => { l.pace = defaults[i][j]; }));
    pick(TOOLS[0]);
  });
  body.addEventListener("click", e => {
    const row = e.target.closest("[data-pick]");
    if (row) {
      const [toolId, limitId] = row.dataset.pick.split(":");
      const tool = TOOLS.find(t => t.id === toolId);
      pick(tool, tool.limits.find(l => l.id === limitId));
      body.querySelector("[data-toggle]").focus();
      return;
    }
    if (e.target.closest("[data-toggle]")) {
      state.open = !state.open;
      render();
      body.querySelector("[data-toggle]").focus();
      return;
    }
    const say = e.target.closest("[data-say]");
    if (say) {
      toast.textContent = SAYS[say.dataset.say];
      toast.hidden = false;
    }
  });

  root.classList.add("live");
  render();
})();

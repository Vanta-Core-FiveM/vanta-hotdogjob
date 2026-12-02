// vanta-hotdogjob page: the stock panel and the cooking skill check. The server decides everything; the skill
// check only reports whether the player hit the zones (a pass improves the odds the server rolls with).
(() => {
    const IN_GAME = typeof GetParentResourceName === 'function';
    const $ = (id) => document.getElementById(id);
    const esc = (t) => String(t ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
    const post = (name, data) => IN_GAME
        ? fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) }).then((r) => r.json()).catch(() => ({}))
        : Promise.resolve(console.log('[preview]', name, data));

    const HOTDOG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 15c-1.5-1.5-1.5-4 0-5.5l5.5-5.5c1.5-1.5 4-1.5 5.5 0"/><path d="M9 20c1.5 1.5 4 1.5 5.5 0l5.5-5.5c1.5-1.5 1.5-4 0-5.5"/><path d="M7 17 17 7"/></svg>';
    const GRADES = [['exotic', 'A'], ['rare', 'B'], ['common', 'C']];
    const LEVELS = [0, 50, 100, 200];

    // ── stock panel ───────────────────────────────────────────────────────────
    function stock(d) {
        const el = $('stock');
        el.classList.toggle('is-hidden', !d.show);
        if (!d.show) return;
        const level = Number(d.level) || 1;
        const rep = Number(d.rep) || 0;
        const next = LEVELS[level] ?? null;
        const from = LEVELS[level - 1] ?? 0;
        const pct = next == null ? 100 : Math.max(0, Math.min(100, ((rep - from) / (next - from)) * 100));
        const s = d.stock || {};
        el.innerHTML = `
            <div class="v-panel hd-stock__card">
                <div class="hd-stock__head"><span>${HOTDOG}</span><strong>Stock</strong><small>Level ${level}</small></div>
                <div class="hd-stock__xp">
                    <div class="v-meter"><span style="width:${pct}%"></span></div>
                    <small>${esc(rep)} rep${next == null ? ' · max level' : ` · ${esc(next)} for level ${level + 1}`}</small>
                </div>
                ${GRADES.map(([key, grade]) => {
                    const row = s[key] || { label: key, count: 0, max: 0 };
                    return `<div class="hd-stock__row"><i class="hd-grade hd-grade--${key}">${grade}</i><span>${esc(row.label)}</span><strong>${esc(row.count)} / ${esc(row.max)}</strong></div>`;
                }).join('')}
                <div class="hd-stock__sell ${d.selling ? 'is-on' : ''}">${d.selling ? 'Selling to locals' : 'Not selling'}</div>
            </div>`;
    }

    // ── skill check ───────────────────────────────────────────────────────────
    const DIFFICULTY = { easy: { rounds: 2, zone: 22, speed: 0.9 }, medium: { rounds: 3, zone: 16, speed: 1.15 }, hard: { rounds: 4, zone: 11, speed: 1.45 } };
    let skill = null;

    function newRound() {
        const s = skill;
        s.zoneStart = 15 + Math.random() * (80 - s.level.zone);
        $('skillZone').style.left = `${s.zoneStart}%`;
        $('skillZone').style.width = `${s.level.zone}%`;
        $('skillCount').textContent = `${s.done + 1} / ${s.level.rounds}`;
        $('skill').classList.remove('is-hit', 'is-miss');
    }

    function tick(t) {
        if (!skill) return;
        if (skill.last == null) skill.last = t;
        const dt = (t - skill.last) / 1000;
        skill.last = t;
        skill.pos += skill.dir * skill.level.speed * 100 * dt;
        if (skill.pos >= 100) { skill.pos = 100; skill.dir = -1; }
        if (skill.pos <= 0) { skill.pos = 0; skill.dir = 1; }
        $('skillNeedle').style.left = `${skill.pos}%`;
        skill.frame = requestAnimationFrame(tick);
    }

    function startSkill(difficulty) {
        const level = DIFFICULTY[difficulty] || DIFFICULTY.medium;
        skill = { level, done: 0, pos: 0, dir: 1, last: null, locked: false };
        newRound();
        $('skill').classList.remove('is-hidden');
        skill.frame = requestAnimationFrame(tick);
    }

    function endSkill(success) {
        if (!skill) return;
        cancelAnimationFrame(skill.frame);
        skill = null;
        setTimeout(() => $('skill').classList.add('is-hidden'), 250);
        post('skillDone', { success });
    }

    function press() {
        const s = skill;
        if (!s || s.locked) return;
        const hit = s.pos >= s.zoneStart && s.pos <= s.zoneStart + s.level.zone;
        $('skill').classList.add(hit ? 'is-hit' : 'is-miss');
        s.locked = true;
        if (!hit) return setTimeout(() => endSkill(false), 300);
        s.done += 1;
        if (s.done >= s.level.rounds) return setTimeout(() => endSkill(true), 300);
        setTimeout(() => { if (skill === s) { s.locked = false; newRound(); } }, 300);
    }

    window.addEventListener('keydown', (e) => {
        if (!skill) return;
        if (e.key === 'Escape') { e.preventDefault(); return endSkill(false); }
        if (e.key === 'e' || e.key === 'E' || e.key === ' ') { e.preventDefault(); if (!e.repeat) press(); }
    });

    window.addEventListener('message', (e) => {
        const d = e.data || {};
        if (d.action === 'stock') stock(d.data || {});
        if (d.action === 'skill') startSkill(d.difficulty);
    });

    if (IN_GAME) {
        post('vantaAccent').then((d) => { if (d && /^#[0-9a-f]{3,8}$/i.test(d.accent || '')) document.documentElement.style.setProperty('--v-accent', d.accent); });
    } else {
        // Outside the game: sample data to check the layout (?skill for the skill check)
        document.body.style.background = 'radial-gradient(ellipse at 60% 40%, #64748b, #1e293b 60%, #0f172a)';
        stock({ show: true, level: 2, rep: 72, selling: true, stock: {
            exotic: { label: 'Perfect (A)', count: 4, max: 30 },
            rare: { label: 'Rare (B)', count: 11, max: 30 },
            common: { label: 'Common (C)', count: 2, max: 30 },
        } });
        if (location.search.includes('skill')) startSkill('medium');
    }
})();

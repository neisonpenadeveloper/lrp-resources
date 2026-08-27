'use strict';

const hud = document.getElementById('hud');

// ── Posición del HUD ────────────────────────────────────────
let posSet = false;

function applyPos(x, y) {
    posSet          = true;
    hud.style.bottom = '';
    hud.style.left   = Math.round(x) + 'px';
    hud.style.top    = Math.round(y) + 'px';
}

// ── Helpers de valores ──────────────────────────────────────
function setVal(id, text, extraClass) {
    const el = document.getElementById(id);
    if (!el) return;
    el.textContent = text;
    if (extraClass !== undefined) el.className = 'val ' + extraClass;
}

function healthClass(v) {
    if (v <= 25) return 'health-low';
    if (v <= 55) return 'health-mid';
    return 'health-high';
}

function genericClass(v, ok) {
    if (v <= 20) return 'low';
    if (v <= 40) return 'mid';
    return ok;
}

function formatMoney(n) {
    return '$' + (Number(n) || 0).toLocaleString('es-CO');
}

// ── Handler de mensajes NUI ─────────────────────────────────
window.addEventListener('message', (e) => {
    const msg = e.data;
    if (!msg || !msg.type) return;

    if (msg.type === 'hud:toggle') {
        hud.classList.toggle('hidden', !msg.visible);
        return;
    }

    if (msg.type === 'hud:setPos') {
        applyPos(msg.pos.x, msg.pos.y);
        return;
    }

    if (msg.type === 'hud:stats') {
        const d = msg.data;
        setVal('val-salud',   d.salud,   healthClass(d.salud));
        setVal('val-chaleco', d.chaleco, d.chaleco > 0 ? 'armor-on' : 'armor-off');
        setVal('val-stamina', d.stamina, genericClass(d.stamina, 'stamina-ok'));
        setVal('val-comida',  d.comida,  genericClass(d.comida,  'food-ok'));
        setVal('val-agua',    d.agua,    genericClass(d.agua,    'water-ok'));

        const ammoRow = document.getElementById('ammo-row');
        if (d.ammo !== null && d.ammo !== undefined) {
            setVal('val-ammo', d.ammo, d.ammo <= 10 ? 'ammo-low' : 'ammo-ok');
            ammoRow.classList.remove('hidden');
        } else {
            ammoRow.classList.add('hidden');
        }
        return;
    }

    if (msg.type === 'hud:info') {
        const d = msg.data;
        if (d.dinero !== undefined) setVal('val-dinero', formatMoney(d.dinero), 'money-val');
        if (d.id     !== undefined) setVal('val-id',     'ID ' + d.id,          'id-val');
        return;
    }
});

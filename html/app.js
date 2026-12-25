// The page of the import and export company (door, desk), of its customers (phone, front desk) and of the parcel lockers, and the small panel for a trip.
// It only shows what the server sends and asks for changes.
const app = document.getElementById('app')
const hud = document.getElementById('hud')
const START = { tab: 'jobs', people: null, confirm: null, busy: false, fields: {}, picked: [], target: '', point: '' }
const S = { labels: {}, data: null, ...START }
const huds = {}

function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue
    if (k === 'class') el.className = v
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-')) el.setAttribute(k, v)
    else el[k] = v
  }
  for (const kid of kids.flat(Infinity)) if (kid !== null && kid !== undefined && kid !== false) el.append(kid)
  return el
}

const NS = 'http://www.w3.org/2000/svg'
const PATHS = { box: 'M3 8l9-5 9 5v9l-9 5-9-5zM3 8l9 5 9-5M12 13v9', close: 'M6 6l12 12M18 6L6 18' }
function icon(name) {
  const svg = document.createElementNS(NS, 'svg')
  svg.setAttribute('viewBox', '0 0 24 24')
  svg.setAttribute('aria-hidden', 'true')
  const path = document.createElementNS(NS, 'path')
  path.setAttribute('d', PATHS[name])
  svg.append(path)
  return svg
}

const list = (x) => (Array.isArray(x) ? x : []) // an empty Lua table can arrive as an object
const t = (key, ...args) => args.reduce((text, a) => text.replace(/%[sd]/, () => a), S.labels[key] ?? key).replaceAll('%%', '%')
const money = (n) => '$' + Number(n || 0).toLocaleString('en-US')

async function post(name, data = {}) {
  try {
    const res = await fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data) })
    return (await res.json()) || { ok: false, err: 'err_generic' }
  } catch {
    return { ok: false, err: 'err_generic' }
  }
}

function toast(text, good) {
  app.querySelector('.toast')?.remove()
  const el = h('div', { class: good ? 'toast good' : 'toast', role: 'alert' }, text)
  app.append(el)
  setTimeout(() => el.remove(), 4500)
}

// One request at a time; afterwards the page is read again. Returns the answer.
async function act(name, data) {
  if (S.busy) return
  S.busy = true
  S.confirm = null
  draw()
  const res = await post(name, data)
  if (!res.close) {
    const again = await post('page')
    if (again.ok) S.data = again
  }
  S.busy = false
  S.people = null
  if (res.ok) S.fields = {}
  draw()
  if (!res.ok || res.msg) toast(t(res.ok ? res.msg : res.err || 'err_generic', ...list(res.args)), res.ok)
  return res
}

const button = (cls, text, onclick, disabled) => h('button', { class: ('btn ' + cls).trim(), onclick, disabled: disabled || S.busy }, text)
// The first press asks, the second does it.
function sure(id, cls, text, question, go, disabled) {
  if (S.confirm === id) return button('stop', question, go, disabled)
  return button(cls, text, () => { S.confirm = id; draw() }, disabled)
}
function field(id, label) {
  return h('input', { class: 'field small', type: 'text', inputMode: 'numeric', maxLength: 9, value: S.fields[id] ?? '', placeholder: label, 'aria-label': label, 'data-field': id,
    oninput: (e) => { S.fields[id] = e.target.value; S.confirm = null } })
}
const number = (id) => { const n = Math.floor(Number(S.fields[id])); return Number.isFinite(n) && String(S.fields[id] ?? '').trim() !== '' ? n : -1 }

function bar(label, value, max, unit = String) {
  const fill = h('i')
  fill.style.width = Math.max(0, Math.min(100, value / Math.max(1, max) * 100)) + '%'
  return h('div', {}, h('div', { class: 'fact' }, h('span', {}, label), h('b', {}, `${unit(value)} / ${unit(max)}`)), h('div', { class: 'bar' }, fill))
}
const card = (...kids) => h('div', { class: 'card' }, ...kids)
const heading = (title, small, ...right) => h('div', { class: 'top' }, h('div', { class: 'name' }, title, small ? h('small', {}, small) : null), ...right)

const NONE = (key) => h('p', { class: 'help' }, t(key))
const chip = (o) => h('span', { class: o.status === 'road' || o.status === 'npc' ? 'chip good' : 'chip' }, t('status_' + o.status) + (o.left ? ', ' + t('ui_minutes', o.left) : ''))
const times = (label, n) => `${label} ×${n}`
// − and + around a number. The value stays between 1 and max.
function stepper(id, max, label, by = 1) {
  const n = Math.min(S.fields[id] || by, max)
  const set = (v) => { S.fields[id] = Math.max(1, Math.min(max, v)); S.confirm = null; draw() }
  return h('div', { class: 'step' },
    h('button', { class: 'btn', disabled: S.busy || n <= 1, title: t('ui_less'), 'aria-label': `${t('ui_less')} ${label}`, onclick: () => set(n > by ? (Math.ceil(n / by) - 1) * by : n - 1) }, '−'),
    h('b', {}, String(n)),
    h('button', { class: 'btn', disabled: S.busy || n >= max, title: t('ui_more'), 'aria-label': `${t('ui_more')} ${label}`, onclick: () => set(n < by ? n + 1 : (Math.floor(n / by) + 1) * by) }, '+'))
}
const picked = (id, max, by = 1) => Math.min(S.fields[id] || by, max)

/* the company */
function saleCard(d) {
  return card(heading(t('company_name'), t('ui_sale_help'), h('div', { class: 'price' }, money(d.sale.price))),
    h('ol', { class: 'steps' }, ['ui_step1', 'ui_step2', 'ui_step3', 'ui_step4'].map((k) => h('li', {}, t(k)))),
    h('div', { class: 'acts' }, sure('buy', 'go', t('ui_buy'), t('ui_buy_sure', money(d.sale.price)), () => act('buy', { price: d.sale.price }), d.sale.blocked)),
    d.sale.blocked ? h('small', {}, t('err_job')) : null)
}

const goesOut = (o) => o.kind === 'order' || o.kind === 'export'
function jobRow(o, d) {
  const on = S.picked.includes(o.id)
  const stock = list(d.goods).find((g) => g.item === o.good)?.stock ?? 0
  const short = goesOut(o) && o.status === 'open' && stock < o.amount
  const toggle = () => { S.picked = on ? S.picked.filter((id) => id !== o.id) : [...S.picked, o.id]; draw() }
  const can = o.status === 'open' && !short
  return h('div', { class: 'row' },
    can ? h('button', { class: 'tick', role: 'checkbox', 'aria-checked': String(on), 'aria-label': `${t('kind_' + o.kind)} ${times(o.item, o.amount)}`, disabled: S.busy || Boolean(d.run) || (!on && S.picked.length >= d.jobsMax), onclick: toggle }, on ? '✓' : '') : h('span', { class: 'tick none' }),
    h('div', { class: 'name' }, `${t('kind_' + o.kind)}: ${times(o.item, o.amount)}`,
      h('small', {}, [o.place || (o.name ? null : t('docks')), o.name, t('ui_crates', o.crates), money(o.price), t('ui_waits', o.minutes)].filter(Boolean).join(' · ')),
      short ? h('small', { class: 'warn' }, t('ui_short', stock)) : null),
    o.status === 'new' ? button('go', t('ui_accept'), () => act('decide', { id: o.id, yes: true })) : chip(o),
    o.kind !== 'import' && (o.status === 'new' || o.status === 'open') ? sure('no_' + o.id, '', t(o.kind === 'export' ? 'ui_cancel' : 'ui_refuse'), t('ui_sure'), () => act('decide', { id: o.id, yes: false })) : null)
}
function tabJobs(d) {
  const jobs = list(d.jobs)
  S.picked = S.picked.filter((id) => jobs.some((o) => o.id === id && o.status === 'open'))
  const mine = jobs.filter((o) => S.picked.includes(o.id))
  const sum = (test) => mine.filter(test).reduce((n, o) => n + o.crates, 0)
  const need = Math.max(sum(goesOut), sum((o) => !goesOut(o)))
  return [d.run ? card(heading(t('ui_run'), t('ui_run_help', d.run.left), sure('back', '', t('ui_run_cancel'), t('ui_sure'), () => act('runCancel'))))
    : h('p', { class: 'help' }, t('ui_jobs_help', d.jobsMax)),
  jobs.length ? card(jobs.map((o) => jobRow(o, d))) : NONE('ui_no_jobs'),
  mine.length && !d.run ? card(heading(t('ui_go_help', mine.length, need), null, list(d.vans).map((v, i) =>
    button(i ? '' : 'go', t(i ? 'ui_truck' : 'ui_van', v.crates), () => act('drive', { ids: S.picked, van: i + 1 }), need > v.crates)))) : null]
}

function tabGoods(d) {
  return [card(h('div', { class: 'bars flat' }, bar(t('ui_room'), d.crates - d.free, d.crates), bar(t('ui_export_left'), d.exportLeft, d.exportLimit || d.exportLeft || 1, money))),
    h('p', { class: 'help' }, t('ui_goods_help')),
    list(d.goods).map((g) => {
      const n = picked('c_' + g.item, d.importMax)
      const cost = n * g.size * g.import
      const out = Math.min(n * g.size, g.stock)
      return card(heading(g.label, [t('ui_in_stock', g.stock), t('ui_price_sell', money(g.sell)), g.buy ? t('ui_price_buy', money(g.buy)) : null].filter(Boolean).join(' · '),
        !g.business && d.role === 'owner' ? button('', t(g.on ? 'ui_buying' : 'ui_not_buying'), () => act('set', { name: g.item, value: !g.on })) : null),
      h('div', { class: 'acts' }, stepper('c_' + g.item, d.importMax, g.label), h('small', { class: 'grow' }, t('ui_crates_of', g.size)),
        sure('i_' + g.item, 'go', `${t('ui_import')} ${money(cost)}`, t('ui_sure'), () => act('import', { item: g.item, crates: n, price: cost }), cost > d.safe || n > d.free),
        g.export ? sure('e_' + g.item, '', `${t('ui_export')} ${money(out * g.export)}`, t('ui_sure'), () => act('export', { item: g.item, crates: n }), out < 1 || out * g.export > d.exportLeft) : null))
    })]
}

function tabMoney(d) {
  return [card(heading(t('ui_safe'), t('ui_safe_help'), h('div', { class: 'price' }, money(d.safe))),
    d.role === 'owner' ? h('div', { class: 'acts' }, field('amount', t('ui_amount')), button('go', t('ui_withdraw'), () => act('withdraw', { amount: number('amount') })), button('', t('ui_deposit'), () => act('deposit', { amount: number('amount') }))) : null),
  h('h2', {}, t('ui_history')),
  list(d.log).length ? card(list(d.log).map((l) => h('div', { class: 'row' }, h('div', { class: 'name' }, t('log_' + l.kind) + (l.item ? ': ' + l.item : ''), h('small', {}, [l.name, new Date(l.created * 1000).toLocaleString()].filter(Boolean).join(' · '))),
    l.amount ? h('b', {}, money(l.amount)) : null))) : NONE('ui_no_history')]
}

async function findPeople() {
  const res = await post('nearby')
  S.people = res.ok ? list(res.people) : []
  draw()
}
const setting = (id, now, range, unit) => card(heading(t('set_' + id), t('set_' + id + '_help', unit(range[0]), unit(range[1])), h('b', {}, unit(now)), field(id, t('ui_amount')), button('', t('ui_save'), () => act('set', { name: id, value: number(id) }))))
function tabManage(d) {
  const team = list(d.team)
  const percent = (n) => n + '%'
  return [h('h2', {}, t('ui_prices')), setting('sell', d.sell, d.sellRange, percent), setting('buy', d.buy, d.buyRange, percent),
    card(heading(t('ui_auto'), t('ui_auto_help'), h('button', { class: 'switch', role: 'switch', 'aria-checked': String(d.auto), 'aria-label': t('ui_auto'), disabled: S.busy, onclick: () => act('set', { name: 'auto', value: !d.auto }) }, t(d.auto ? 'ui_on' : 'ui_off')))),
    h('h2', {}, t('ui_upgrades')), list(d.upgrades).map((u) => card(heading(t('up_' + u.name) + (u.level ? ` ${u.level} / ${u.max}` : ''), t('up_' + u.name + '_help'),
      u.price ? sure('up_' + u.name, '', money(u.price), t('ui_buy_sure', money(u.price)), () => act('upgrade', { name: u.name, price: u.price })) : h('span', { class: 'chip good' }, t('ui_have'))))),
    h('h2', {}, t('ui_team', team.length, d.maxTeam)),
    card(h('small', {}, t('ui_team_help')),
      team.map((p) => h('div', { class: 'person' }, h('span', {}, p.name), sure('fire_' + p.cid, '', t('ui_fire'), t('ui_sure'), () => act('fire', { cid: p.cid })))),
      S.people ? h('div', { class: 'people' }, S.people.length ? S.people.map((p) => h('div', { class: 'person' }, h('span', {}, p.name), button('go', t('ui_hire'), () => act('hire', { target: p.id })))) : h('small', {}, t('ui_nobody')))
        : team.length < d.maxTeam ? h('div', { class: 'acts' }, button('', t('ui_find'), findPeople)) : null),
    setting('wage', d.wage, [0, d.maxWage], money),
    h('h2', {}, t('ui_sell')),
    card(heading(t('ui_sell'), t('ui_sell_help', d.sellBack), sure('sell', '', money(d.sale_price), t('ui_sell_sure'), () => act('sell', { price: d.sale_price }), Boolean(d.run))))]
}

/* customers */
function myOrders(d) {
  const mine = list(d.orders)
  return mine.length ? [h('h2', {}, t('ui_my_orders', mine.length, d.max || mine.length)), card(mine.map((o) => h('div', { class: 'row' },
    h('div', { class: 'name' }, `${t('kind_' + (o.kind === 'offer' ? 'offer' : 'order'))}: ${times(o.item, o.amount)}`, h('small', {}, [o.place, money(o.price)].filter(Boolean).join(' · '))),
    chip(o), o.status === 'new' || o.status === 'open' ? sure('x_' + o.id, '', t('ui_cancel'), t('ui_sure'), () => act('cancel', { id: o.id })) : null)))] : null
}
function select(id, label, options, value) {
  return h('label', { class: 'pick' }, h('span', {}, label), h('select', { class: 'field wide', onchange: (e) => { S[id] = e.target.value; S.confirm = null; draw() } }, options.map((o) => h('option', { value: o.key, selected: o.key === value }, o.label))))
}
function shopPage(d) {
  const boxes = list(d.lockers)
  const waiting = boxes.length ? [h('h2', {}, t('ui_ready')), card(boxes.map((b) => h('div', { class: 'row' }, h('div', { class: 'name' }, times(b.item, b.amount), h('small', {}, b.place)))))] : null
  if (!d.open) return [h('p', { class: 'help' }, t('ui_closed')), waiting, myOrders(d)]
  const targets = [{ key: '', label: t('ui_me') }, ...list(d.targets)]
  const points = list(d.points)
  const point = points.some((p) => p.key === S.point) ? S.point : points[0]?.key
  const target = targets.find((x) => x.key === S.target) || targets[0]
  return [h('p', { class: 'help' }, t('ui_shop_help'), h('small', {}, t('ui_sell_hint'))),
    d.fee ? h('p', { class: 'notice' }, t('ui_courier', money(d.fee.trip), money(d.fee.crate))) : null,
    card(targets.length > 1 ? select('target', t('ui_for'), targets, target.key) : null,
      target.key ? h('small', {}, t('ui_from_safe', money(target.safe))) : select('point', t('ui_to'), points, point)),
    card(list(d.goods).filter((g) => (g.business || '') === target.key).map((g) => {
      const max = g.size * d.crates
      const n = picked('n_' + g.item, max, 5)
      const price = n * g.price + (d.fee ? d.fee.trip + d.fee.crate * Math.ceil(n / g.size) : 0)
      return h('div', { class: 'row' }, h('div', { class: 'name' }, g.label, h('small', {}, [t('ui_each', money(g.price)), g.stock >= n ? t('ui_have_it') : t('ui_must_import'), g.buy ? t('ui_price_buy', money(g.buy)) : null].filter(Boolean).join(' · '))),
        stepper('n_' + g.item, max, g.label, 5), sure('o_' + g.item, 'go', money(price), t('ui_buy_sure', money(price)), () => act('order', { target: target.key, item: g.item, amount: n, point, price })))
    })), waiting, myOrders(d)]
}
function lockerPage(d) {
  const goods = list(d.goods)
  const sell = list(d.sell)
  return [h('h2', {}, t('ui_in_locker')),
    goods.length ? card(goods.map((g) => h('div', { class: 'row' }, h('div', { class: 'name' }, times(g.label, g.amount)), button('go', t('ui_take'), () => act('take', { item: g.item }))))) : NONE('ui_locker_empty'),
    h('h2', {}, t('ui_sell_goods')), h('p', { class: 'help' }, t(d.open ? 'ui_sell_goods_help' : 'ui_closed')),
    sell.length ? card(sell.map((g) => {
      const n = picked('s_' + g.item, g.max, 5)
      return h('div', { class: 'row' }, h('div', { class: 'name' }, g.label, h('small', {}, `${t('ui_you_have', g.have)} · ${t('ui_each', money(g.price))}`)),
        stepper('s_' + g.item, g.max, g.label, 5), sure('f_' + g.item, 'go', t('ui_sell_for', money(n * g.price)), t('ui_sure'), () => act('offer', { item: g.item, amount: n, price: n * g.price })))
    })) : d.open ? NONE('ui_nothing_to_sell') : null, myOrders(d)]
}

const TABS = { jobs: tabJobs, goods: tabGoods, money: tabMoney, manage: tabManage }

function body(d) {
  if (d.mode === 'locker') return lockerPage(d)
  if (d.mode === 'shop') return shopPage(d)
  if (d.sale) return saleCard(d)
  return (TABS[S.tab] || tabJobs)(d)
}

function draw() {
  const d = S.data
  if (!d) return
  const close = t('ui_close')
  const scroll = app.querySelector('.view')?.scrollTop || 0
  const label = document.activeElement?.getAttribute?.('aria-label')
  const tabs = d.mode === 'company' && d.role ? Object.keys(TABS).filter((k) => k !== 'manage' || d.role === 'owner') : null
  const view = body(d)
  app.replaceChildren(
    h('div', { class: 'head' }, h('div', { class: 'logo' }, icon('box')), h('h1', {}, d.mode === 'locker' ? t('locker') : t('company_name'), h('small', {}, d.place || (d.owner ? t('ui_owned_by', d.owner) : t('blip_sale')))), h('button', { class: 'x', title: close, 'aria-label': close, onclick: () => post('close') }, icon('close'))),
    tabs ? h('div', { class: 'tabs', role: 'tablist' }, tabs.map((k) => h('button', { class: 'btn', role: 'tab', 'aria-selected': String(S.tab === k), onclick: () => { S.tab = k; S.confirm = null; draw(); app.querySelector('.view').scrollTop = 0 } }, t('tab_' + k)))) : '',
    h('div', { class: 'view' }, ...[view].flat(Infinity).filter(Boolean)))
  app.querySelector('.view').scrollTop = scroll
  if (label) [...app.querySelectorAll('[aria-label]')].find((el) => el.getAttribute('aria-label') === label)?.focus()
}

function drawHud() {
  hud.replaceChildren(...Object.values(huds).map((d) => h('div', { class: 'box' }, h('b', {}, d.title), h('small', {}, d.text), d.count ? h('div', { class: 'fact' }, d.count) : null, d.left ? h('div', { class: 'fact' }, d.left) : null)))
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'close') app.hidden = true
  if (data.action === 'open') {
    Object.assign(S, START, { labels: data.labels, data: data.data, fields: {}, picked: [] })
    app.hidden = false
    draw()
    app.querySelector('.view').scrollTop = 0
  }
  if (data.action === 'hud') {
    if (data.data) huds[data.id] = data.data
    else delete huds[data.id]
    drawHud()
  }
})
window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !app.hidden) post('close') })

#!/usr/bin/env node
// The planner's essentials the addon ships (design 018, decision 13), read from the site's public API and written as
// GoldForever_Professions/ReadModels/ProfessionsData.lua: for each of Forever's professions its recipes (skill-up levels,
// where each is learned and at what cost, reagents, tools), the vendor prices of what they take and make, the fees and
// levels of its ranks, and where its trainers stand. GETs only, from the public API, never the database.
//
//   node tools/professions-data.mjs                      # from https://gold-forever.app
//   node tools/professions-data.mjs --api http://127.0.0.1:8380
//   node tools/professions-data.mjs --from <dir>         # recipes.json, recipe-ranks.json, trainers.json, items.json saved before
//
// Run at each addon release (addon-release.yml); commit what it writes.
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const repo = path.join(path.dirname(fileURLToPath(import.meta.url)), '..')
const OUT = path.join(repo, 'GoldForever_Professions', 'ReadModels', 'ProfessionsData.lua')
// The site's profession guides (camp-content/guides.json): the professions the planner plans, by skill line.
const PROFESSIONS = { 171: 'Alchemy', 164: 'Blacksmithing', 185: 'Cooking', 333: 'Enchanting', 202: 'Engineering', 129: 'First Aid', 165: 'Leatherworking', 197: 'Tailoring' }
const RANKS = ['Apprentice', 'Journeyman', 'Expert', 'Artisan']
// The file's ceiling (decision 13: about 300 KB at most).
const MAX_BYTES = 300 * 1024

const option = (flag) => {
  const at = process.argv.indexOf(flag)
  return at < 0 ? undefined : process.argv[at + 1]
}

async function read(name, query) {
  const from = option('--from')
  if (from) return JSON.parse(fs.readFileSync(path.join(from, `${name}.json`), 'utf8'))
  const base = (option('--api') ?? 'https://gold-forever.app').replace(/\/$/, '')
  const url = `${base}/api/v1/${name}${query}`
  const res = await fetch(url, { headers: { accept: 'application/json' } })
  if (!res.ok) throw new Error(`${url}: ${res.status}`)
  return res.json()
}

// A Lua value, compact: nil, a number, a string, or a table of them (an array positional, holes as nil).
function lua(v) {
  if (v === undefined || v === null) return 'nil'
  if (typeof v === 'boolean') return v ? 'true' : 'false'
  if (typeof v === 'number') return Number.isInteger(v) ? String(v) : String(Math.round(v * 1000) / 1000)
  if (typeof v === 'string') return JSON.stringify(v)
  if (Array.isArray(v)) {
    let end = v.length
    while (end > 0 && (v[end - 1] === undefined || v[end - 1] === null)) end--
    return `{${v.slice(0, end).map(lua).join(',')}}`
  }
  return `{${Object.entries(v).filter(([, x]) => x !== undefined && x !== null).map(([k, x]) => `${/^[A-Za-z_]\w*$/.test(k) ? k : `[${lua(Number(k))}]`}=${lua(x)}`).join(',')}}`
}

const SOURCE = { trainer: 't', vendor: 'v', unknown: 'u' }
const SIDE = { horde: 'h', alliance: 'a' }

// A trainer's service teaching a rank of the profession on `line`: by the rank the server read from its name in any
// language, else by its English rank word (skillPlan.ts teachesRank).
function rankOf(service, line) {
  const ofLine = service.skillLine != null ? service.skillLine === line : service.skill === PROFESSIONS[line]
  if (!ofLine) return undefined
  if (service.teachesRank) return service.teachesRank
  const word = RANKS.find((r) => service.name.startsWith(`${r} `))
  return word?.toLowerCase()
}

// Whether a trainer teaches the profession on `line` at all (skillPlan.ts teaches, with no rank).
const teaches = (trainer, line) =>
  trainer.services.some((s) => (s.skillLine != null ? s.skillLine === line : s.skill === PROFESSIONS[line] || s.name.endsWith(` ${PROFESSIONS[line]}`)))

async function main() {
  const [recipes, ranks, trainers, items] = await Promise.all([
    read('recipes', '?game=forever'),
    read('recipe-ranks', ''),
    read('trainers', '?game=forever'),
    read('items', '?game=forever'),
  ])
  const itemById = new Map(items.map((i) => [i.id, i]))
  const wanted = new Set()
  const byLine = {}
  for (const line of Object.keys(PROFESSIONS).map(Number)) byLine[line] = []
  for (const r of recipes) {
    const rank = ranks[r.id]
    if (!(r.skillLine in byLine) || !rank) continue
    const reagents = r.reagents.flatMap((g) => [g.options ? g.options : g.itemId, g.count])
    for (const g of r.reagents) for (const id of g.options ?? [g.itemId]) wanted.add(id)
    if (r.outputItemId) wanted.add(r.outputItemId)
    for (const tool of rank.tools ?? []) for (const id of tool) wanted.add(id)
    const t = r.teachingItem
    const teach = t && [t.itemId, t.requiredSkill, t.vendorPrice, t.vendor && (SIDE[t.vendor.side] ?? '')]
    // { id, output, yield, reagents (item or options, count, …), source, training cost, required skill, teaching item
    //   (item, required skill, vendor price, side), cooldown, orange, yellow, green, grey, skill-ups, tools, random }
    byLine[r.skillLine].push([
      r.id, r.outputItemId ?? undefined, r.yield === 1 ? undefined : r.yield, reagents, SOURCE[r.source] ?? 'u', r.trainingCost, r.requiredSkill, teach,
      r.cooldownSeconds, rank.orange, rank.yellow, rank.green, rank.grey, rank.skillUps === 1 ? undefined : rank.skillUps, rank.tools?.length ? rank.tools : undefined,
      r.random ? true : undefined,
    ])
  }
  // What a vendor sells (buy) and pays (sell) for each item the recipes take, make or need as a tool.
  const prices = {}
  for (const id of [...wanted].sort((a, b) => a - b)) {
    const item = itemById.get(id)
    if (item && (item.vendorBuy || item.vendorSell)) prices[id] = [item.vendorBuy, item.vendorSell || undefined]
  }
  // Each profession's rank services { rank, cost, level } and its trainers { npcId, map, x, y, side }.
  const rankServices = {}
  const places = {}
  for (const line of Object.keys(PROFESSIONS).map(Number)) {
    rankServices[line] = trainers.flatMap((t) => t.services.flatMap((s) => {
      const rank = rankOf(s, line)
      return rank && s.cost !== undefined ? [[rank, s.cost, s.level || undefined]] : []
    }))
    places[line] = trainers
      .filter((t) => t.place && teaches(t, line))
      .sort((a, b) => a.npcId - b.npcId)
      .map((t) => [t.npcId, t.place.map, t.place.x, t.place.y, SIDE[t.place.side]])
  }
  const counts = Object.entries(byLine).map(([line, list]) => `${PROFESSIONS[line]} ${list.length}`).join(', ')
  const body = [
    '-- Generated by tools/professions-data.mjs from the site\'s public API: do not edit. Run it again at each release.',
    `-- ${new Date().toISOString().slice(0, 10)}: ${counts}.`,
    '-- The planner\'s essentials (design 018, decision 13), read by ProfessionsOwnPlan.lua:',
    '-- recipes[line]: { id, output, yield (nil: 1), reagents { item or { options }, count, … }, source ("t" trainer, "v" vendor,',
    '--   "u" unknown), training cost, required skill, teaching item { item, required skill, vendor price, the side of its vendor ("h", "a", "" unknown; nil: no vendor) },',
    '--   cooldown seconds, orange, yellow, green, grey, skill-ups (nil: 1), tools { { item, … }, … }, random };',
    '-- items[id]: { vendor buy, vendor sell }; ranks[line]: { { rank, cost, level }, … } as trainers teach them;',
    '-- trainers[line]: { { npc, ui map, x, y (0-1000), side }, … }.',
    'local _, ns = ...',
    '-- Forever\'s catalogue: retail plans none, and keeps none in memory.',
    'if ns.retail then',
    '\treturn',
    'end',
    'ns.ProfessionsData = {',
    `at=${lua(new Date().toISOString().slice(0, 10))},`,
    'recipes={',
    ...Object.entries(byLine).map(([line, list]) => `[${line}]={\n${list.map(lua).join(',\n')}},`),
    '},',
    `items=${lua(prices)},`,
    `ranks=${lua(rankServices)},`,
    `trainers=${lua(places)},`,
    '}',
    '',
  ].join('\n')
  const bytes = Buffer.byteLength(body)
  if (bytes > MAX_BYTES) throw new Error(`${bytes} bytes: over the ${MAX_BYTES} the addon may ship`)
  fs.mkdirSync(path.dirname(OUT), { recursive: true })
  fs.writeFileSync(OUT, body)
  console.log(`${path.relative(repo, OUT)}: ${bytes} bytes; ${counts}; ${Object.keys(prices).length} items`)
}

main().catch((e) => {
  console.error(e instanceof Error ? e.message : String(e))
  process.exitCode = 1
})

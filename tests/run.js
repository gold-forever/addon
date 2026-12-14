// Runs the addon's Lua unit tests on fengari. The game runs Lua 5.1 and fengari 5.3; the tested
// code avoids everything that differs between them.
//
// Every addon file is compiled (not run) so syntax errors fail here instead of in game, then each
// *_test.lua file runs with the addon sources available as SOURCES[name] and the harness of helpers.lua.

const fs = require('fs')
const path = require('path')
const { lua, lauxlib, lualib, to_luastring } = require('fengari')

const repo = path.join(__dirname, '..')
// The addons: the core, and the auction house panel, the profession window and the auction house window it loads on demand.
const addons = ['GoldForever', 'GoldForever_Auctions', 'GoldForever_Professions', 'GoldForever_AuctionHouse']
// The addons' own files, in their layer folders (not Libs/): keyed by file name, with the TOC's path and
// the addon beside it.
const addonPaths = {}
const addonOf = {}
for (const addon of addons) {
  for (const layer of fs.readdirSync(path.join(repo, addon), { withFileTypes: true })) {
    if (!layer.isDirectory() || layer.name === 'Libs') continue
    for (const f of fs.readdirSync(path.join(repo, addon, layer.name)).filter((f) => f.endsWith('.lua'))) {
      if (addonPaths[f]) throw new Error(`${f} is in two folders`)
      addonPaths[f] = `${layer.name}\\${f}`
      addonOf[f] = addon
    }
  }
  // A file beside the TOCs, in no layer: the public API.
  for (const f of fs.readdirSync(path.join(repo, addon)).filter((f) => f.endsWith('.lua'))) {
    if (addonPaths[f]) throw new Error(`${f} is in two folders`)
    addonPaths[f] = f
    addonOf[f] = addon
  }
}
const addonFiles = Object.keys(addonPaths)
const source = (name) => fs.readFileSync(path.join(repo, addonOf[name], ...addonPaths[name].split('\\')), 'utf8')
const tocs = addons.flatMap((addon) => fs.readdirSync(path.join(repo, addon)).filter((f) => f.endsWith('.toc')).map((toc) => ({ addon, toc })))
// `node run.js planner path` runs only the tests whose names hold one of the words, and no smoke run.
const only = process.argv.slice(2).filter((a) => !a.startsWith('--'))
const tests = fs.readdirSync(__dirname).filter((f) => f.endsWith('_test.lua') && (only.length === 0 || only.some((w) => f.includes(w))))
// The glossary: GF_GLOSSARY, else gold-forever checked out beside this repository (beside its main checkout,
// from a worktree). Without it glossary_test.lua fails, but on CI, which checks out this repository alone.
const mainCheckout = path.dirname(path.resolve(repo, String(require('child_process').spawnSync('git', ['rev-parse', '--git-common-dir'], { cwd: repo }).stdout).trim() || '.git'))
const glossaryPath = process.env.GF_GLOSSARY || path.join(mainCheckout, '..', 'gold-forever', 'docs', 'i18n', 'glossary.md')
const glossary = fs.existsSync(glossaryPath) ? fs.readFileSync(glossaryPath, 'utf8') : null
const skipGlossary = !glossary && Boolean(process.env.CI)
if (skipGlossary) console.log(`- glossary_test.lua skipped on CI: no ${glossaryPath}`)

function state() {
  const L = lauxlib.luaL_newstate()
  lualib.luaL_openlibs(L)
  lua.lua_newtable(L)
  for (const name of addonFiles) {
    lua.lua_pushstring(L, to_luastring(source(name)))
    lua.lua_setfield(L, -2, to_luastring(name))
  }
  lua.lua_setglobal(L, to_luastring('SOURCES'))
  // Each file's path as the TOCs list it, as PATHS[name].
  lua.lua_newtable(L)
  for (const name of addonFiles) {
    lua.lua_pushstring(L, to_luastring(addonPaths[name]))
    lua.lua_setfield(L, -2, to_luastring(name))
  }
  lua.lua_setglobal(L, to_luastring('PATHS'))
  // Each file's addon, as ADDON[name].
  lua.lua_newtable(L)
  for (const name of addonFiles) {
    lua.lua_pushstring(L, to_luastring(addonOf[name]))
    lua.lua_setfield(L, -2, to_luastring(name))
  }
  lua.lua_setglobal(L, to_luastring('ADDON'))
  // Each addon's three TOCs, as TOCS[name], and whether each file a TOC lists is in its addon's folder
  // (FILES["addon\\path"], for toc_test.lua).
  lua.lua_newtable(L)
  for (const { addon, toc } of tocs) {
    lua.lua_pushstring(L, to_luastring(fs.readFileSync(path.join(repo, addon, toc), 'utf8')))
    lua.lua_setfield(L, -2, to_luastring(toc))
  }
  lua.lua_setglobal(L, to_luastring('TOCS'))
  lua.lua_newtable(L)
  for (const { addon, toc } of tocs) {
    for (const line of fs.readFileSync(path.join(repo, addon, toc), 'utf8').split(/\r?\n/)) {
      const file = line.trim()
      if (file && !file.startsWith('#')) {
        lua.lua_pushboolean(L, fs.existsSync(path.join(repo, addon, ...file.split('\\'))))
        lua.lua_setfield(L, -2, to_luastring(`${addon}\\${file}`))
      }
    }
  }
  lua.lua_setglobal(L, to_luastring('FILES'))
  // The game's global date, with UTC ("!") formats that hold in every time zone (gamedate.lua).
  const gamedate = fs.readFileSync(path.join(__dirname, 'gamedate.lua'), 'utf8')
  if (lauxlib.luaL_dostring(L, to_luastring(gamedate)) !== lua.LUA_OK) {
    throw new Error(`gamedate.lua: ${lua.lua_tojsstring(L, -1)}`)
  }
  // The client's message formats in English (clienttext.lua), as the game's globals.
  const clientText = fs.readFileSync(path.join(__dirname, 'clienttext.lua'), 'utf8')
  if (lauxlib.luaL_dostring(L, to_luastring(clientText)) !== lua.LUA_OK) {
    throw new Error(`clienttext.lua: ${lua.lua_tojsstring(L, -1)}`)
  }
  // The shared glossary of the game's and the site's words (gold-forever docs/i18n/glossary.md), as GLOSSARY,
  // when that repository is checked out beside this one or GF_GLOSSARY names the file (glossary_test.lua).
  if (glossary) {
    lua.lua_pushstring(L, to_luastring(glossary))
    lua.lua_setglobal(L, to_luastring('GLOSSARY'))
  }
  // The shared harness: eq, near and checks() (helpers.lua).
  const helpers = fs.readFileSync(path.join(__dirname, 'helpers.lua'), 'utf8')
  if (lauxlib.luaL_loadbuffer(L, to_luastring(helpers), null, to_luastring('@helpers.lua')) !== lua.LUA_OK || lua.lua_pcall(L, 0, 0, 0) !== lua.LUA_OK) {
    throw new Error(`helpers.lua: ${lua.lua_tojsstring(L, -1)}`)
  }
  // The golden comparison's dump of the save (savedump.lua), as SAVEDUMP, for savedump_test.lua.
  lua.lua_pushstring(L, to_luastring(fs.readFileSync(path.join(__dirname, 'savedump.lua'), 'utf8')))
  lua.lua_setglobal(L, to_luastring('SAVEDUMP'))
  // The names the addon's files read and set on ns (nsnames.lua), for names_test.lua.
  const names = fs.readFileSync(path.join(__dirname, 'nsnames.lua'), 'utf8')
  if (lauxlib.luaL_loadbuffer(L, to_luastring(names), null, to_luastring('@nsnames.lua')) !== lua.LUA_OK || lua.lua_pcall(L, 0, 0, 0) !== lua.LUA_OK) {
    throw new Error(`nsnames.lua: ${lua.lua_tojsstring(L, -1)}`)
  }
  return L
}

// The JSON fixtures in fixtures/ (the site's planner's, gf#436) as Lua chunks, FIXTURES[name] = "return { … }", for a
// test that names FIXTURES: an object's keys as strings, null as nil.
function luaValue(v) {
  if (v === null || v === undefined) return 'nil'
  if (typeof v === 'number' || typeof v === 'boolean') return String(v)
  if (typeof v === 'string') return JSON.stringify(v)
  if (Array.isArray(v)) return `{${v.map(luaValue).join(',')}}`
  return `{${Object.entries(v).map(([k, x]) => `[${JSON.stringify(k)}]=${luaValue(x)}`).join(',')}}`
}
const fixturesDir = path.join(__dirname, 'fixtures')
let fixtureChunks
function setFixtures(L) {
  fixtureChunks ??= fs.readdirSync(fixturesDir).filter((f) => f.endsWith('.json'))
    .map((f) => [f.replace(/\.json$/, ''), `return ${luaValue(JSON.parse(fs.readFileSync(path.join(fixturesDir, f), 'utf8')))}`])
  lua.lua_newtable(L)
  for (const [name, chunk] of fixtureChunks) {
    lua.lua_pushstring(L, to_luastring(chunk))
    lua.lua_setfield(L, -2, to_luastring(name))
  }
  lua.lua_setglobal(L, to_luastring('FIXTURES'))
}

let failed = 0
for (const name of addonFiles) {
  const L = state()
  if (lauxlib.luaL_loadbuffer(L, to_luastring(source(name)), null, to_luastring('@' + name)) !== lua.LUA_OK) {
    console.error(`✗ ${name} does not compile: ${lua.lua_tojsstring(L, -1)}`)
    failed++
  } else {
    console.log(`✓ ${name} compiles`)
  }
}
// Lua 5.2+ syntax the game's Lua 5.1 refuses, though fengari (5.3) and LuaJIT accept some of it: goto and
// ::labels::, // and the bitwise operators. Read with strings and comments taken out.
function code(source) {
  let out = ''
  let i = 0
  const longBracket = (at) => {
    const m = /^\[(=*)\[/.exec(source.slice(at, at + 64))
    return m && m[1].length
  }
  while (i < source.length) {
    const c = source[i]
    if (c === '-' && source[i + 1] === '-') {
      const level = longBracket(i + 2)
      if (level !== null) {
        const close = source.indexOf(']' + '='.repeat(level) + ']', i)
        const end = close < 0 ? source.length : close + level + 2
        out += source.slice(i, end).replace(/[^\n]/g, '')
        i = end
      } else {
        while (i < source.length && source[i] !== '\n') i++
      }
      out += ' '
    } else if (c === '[' && longBracket(i) !== null) {
      const level = longBracket(i)
      const close = source.indexOf(']' + '='.repeat(level) + ']', i)
      const end = close < 0 ? source.length : close + level + 2
      out += '""' + source.slice(i, end).replace(/[^\n]/g, '')
      i = end
    } else if (c === '"' || c === "'") {
      i++
      const start = i
      while (i < source.length && source[i] !== c && source[i] !== '\n') i += source[i] === '\\' ? 2 : 1
      i++
      out += '""' + source.slice(start, i).replace(/[^\n]/g, '')
    } else {
      out += c
      i++
    }
  }
  return out
}
const NEWER = [
  [/\bgoto\b/, 'goto'],
  [/::\s*[A-Za-z_]\w*\s*::/, 'a ::label::'],
  [/\/\//, 'floor division //'],
  [/&|\||<<|>>|~(?!=)/, 'a bitwise operator'],
]
for (const name of addonFiles) {
  const lines = code(source(name)).split('\n')
  for (const [pattern, what] of NEWER) {
    const at = lines.findIndex((l) => pattern.test(l))
    if (at >= 0) {
      console.error(`✗ ${name}:${at + 1} uses ${what}, which Lua 5.1 does not have`)
      failed++
    }
  }
}
for (const name of tests) {
  if (name === 'glossary_test.lua' && skipGlossary) continue
  if (name === 'glossary_test.lua' && !glossary) {
    console.error(`✗ glossary_test.lua: no glossary at ${glossaryPath}: check gold-forever out beside this repository, or set GF_GLOSSARY`)
    failed++
    continue
  }
  const L = state()
  const source = fs.readFileSync(path.join(__dirname, name), 'utf8')
  if (source.includes('FIXTURES')) setFixtures(L)
  const ok =
    lauxlib.luaL_loadbuffer(L, to_luastring(source), null, to_luastring('@' + name)) === lua.LUA_OK &&
    lua.lua_pcall(L, 0, 1, 0) === lua.LUA_OK
  if (!ok) {
    console.error(`✗ ${name}: ${lua.lua_tojsstring(L, -1)}`)
    failed++
  } else {
    console.log(`✓ ${name}: ${lua.lua_tojsstring(L, -1)} checks`)
  }
}
// The whole addon on the stand-in game API, when luajit is installed: the session smoke.lua plays, on
// both clients, as an Alliance and a Horde character; then a made-up save the size of a heavy player's
// (bigsave.lua) on both clients. A run fails on an assert, or on any error the addon recorded.
//
// Each run's save is compared with its golden copy in golden/ (savedump.lua writes both), so a change to
// what the addon records fails here. When the change is meant: `npm run golden` writes them anew.
const { spawnSync } = require('child_process')
const os = require('os')
const goldenDir = path.join(__dirname, 'golden')
const updateGolden = process.argv.includes('--golden')
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'gf-smoke-'))
// The lines one text has more of than the other, in its order.
function extra(lines, than) {
  const left = new Map()
  for (const l of than) left.set(l, (left.get(l) ?? 0) + 1)
  return lines.filter((l) => {
    const n = left.get(l) ?? 0
    left.set(l, n - 1)
    return n <= 0
  })
}
function compareGolden(label, name, dump, as = (text) => text) {
  const file = path.join(goldenDir, `${name}.txt`)
  const actual = as(fs.readFileSync(dump, 'utf8'))
  if (updateGolden) {
    fs.mkdirSync(goldenDir, { recursive: true })
    fs.writeFileSync(file, actual)
    console.log(`  golden/${name}.txt written`)
    return true
  }
  if (!fs.existsSync(file)) {
    console.error(`✗ ${label}: no golden/${name}.txt; npm run golden writes it`)
    return false
  }
  const golden = fs.readFileSync(file, 'utf8')
  if (golden === actual) return true
  const was = golden.split('\n')
  const now = actual.split('\n')
  const show = (sign, lines) => lines.slice(0, 20).map((l) => `  ${sign} ${l.slice(0, 200)}`).concat(lines.length > 20 ? [`  ${sign} … and ${lines.length - 20} more`] : [])
  console.error(`✗ ${label}: the save differs from golden/${name}.txt (npm run golden writes it anew, when the change is meant)`)
  console.error([...show('golden', extra(was, now)), ...show('now   ', extra(now, was))].join('\n'))
  return false
}
// A run without a golden copy (name null) is judged by its exit alone.
function smoke(label, name, env, as) {
  const dump = path.join(scratch, `${name ?? 'unsaved'}.txt`)
  const run = spawnSync('luajit', ['tests/smoke.lua', 'GoldForever'], { cwd: repo, env: { ...process.env, ...env, GF_SMOKE_DUMP: dump }, maxBuffer: 64 << 20 })
  const out = String(run.stdout)
  if (run.status !== 0) {
    // The session's dump of the save is long: the end, where the failure is, without the chat.
    const lines = out.split('\n').filter((l) => !l.startsWith('[chat]'))
    console.error(`✗ ${label}:\n${lines.slice(-40).join('\n')}${run.stderr}`)
    failed++
    return false
  }
  if (name && !compareGolden(label, name, dump, as)) {
    failed++
    return false
  }
  return out
}
if (only.length > 0) {
  console.log('- smoke runs skipped: only some tests asked for')
} else if (spawnSync('luajit', ['-v']).status === 0) {
  for (const interfaceNumber of ['16001', '120105']) {
    for (const faction of ['Alliance', 'Horde']) {
      const out = smoke(`session on ${interfaceNumber} as ${faction}`, `session-${interfaceNumber}-${faction.toLowerCase()}`, { GF_SMOKE_INTERFACE: interfaceNumber, GF_SMOKE_FACTION: faction })
      if (out) console.log(`✓ session on ${interfaceNumber} as ${faction}: ${out.match(/SCAN BUDGET .*?mean [\d.]+ ms a frame/)?.[0] ?? ''}`)
    }
  }
  // The same session on a French, German, Spanish (Spain's and Latin America's), Brazilian, Korean, Chinese
  // (Simplified and Traditional), Italian and Russian client: what the addon shows is in that language, and the
  // save it writes is the English session's, byte for byte but for the client's language it records (only what
  // is shown is translated). On the Korean and Chinese clients no text is drawn in the bundled fonts (smoke.lua).
  for (const [locale, language] of [['frFR', 'French'], ['deDE', 'German'], ['esES', 'Spanish'], ['esMX', 'Latin-American Spanish'], ['ptBR', 'Brazilian Portuguese'], ['koKR', 'Korean'], ['zhCN', 'Simplified Chinese'], ['zhTW', 'Traditional Chinese'], ['itIT', 'Italian'], ['ruRU', 'Russian']]) {
    for (const interfaceNumber of ['16001', '120105']) {
      const name = updateGolden ? null : `session-${interfaceNumber}-alliance`
      const out = smoke(`${language} session on ${interfaceNumber}`, name, { GF_SMOKE_INTERFACE: interfaceNumber, GF_SMOKE_FACTION: 'Alliance', GF_SMOKE_LOCALE: locale },
        (text) => text.replace(`client.locale = "${locale}"`, 'client.locale = "enUS"'))
      if (out) console.log(`✓ ${language} session on ${interfaceNumber}, the English save: ${out.match(/WORDING \d+ .*/)?.[0] ?? ''}`)
    }
  }
  const save = path.join(scratch, 'GoldForever.lua')
  fs.writeFileSync(save, spawnSync('luajit', [path.join(__dirname, 'bigsave.lua')], { maxBuffer: 64 << 20 }).stdout)
  for (const interfaceNumber of ['16001', '120105']) {
    const out = smoke(`big save on ${interfaceNumber}`, `bigsave-${interfaceNumber}`, { GF_SMOKE_INTERFACE: interfaceNumber, GF_SMOKE_SAVE: save, GF_SMOKE_GUID: 'Player-3666-0000000A' })
    if (out) console.log(`✓ big save on ${interfaceNumber}: ${out.match(/MEMORY .*/)?.[0] ?? ''}; ${out.match(/SAVE .*/)?.[0] ?? ''}`)
  }
  // A follower dungeon on the big save, frame by frame (addon#53).
  const dungeon = smoke('dungeon on the big save', null, { GF_SMOKE_INTERFACE: '120105', GF_SMOKE_SAVE: save, GF_SMOKE_GUID: 'Player-3666-0000000A', GF_SMOKE_DUNGEON: '1' })
  if (dungeon) console.log(`✓ dungeon on the big save: ${dungeon.match(/dungeon: the worst frame +(.*)/)?.[1] ?? ''}`)
} else if (process.env.CI) {
  // CI installs luajit first: without it the gate would pass on the unit tests alone.
  console.error('✗ no luajit: the smoke runs cannot run')
  failed++
} else {
  console.log('- smoke runs skipped: no luajit')
}
fs.rmSync(scratch, { recursive: true, force: true })
// The tools' tests on Node's own runner (*.test.mjs), filtered by the same words.
const nodeTests = fs.readdirSync(__dirname).filter((f) => f.endsWith('.test.mjs') && (only.length === 0 || only.some((w) => f.includes(w))))
if (nodeTests.length > 0) {
  const run = spawnSync(process.execPath, ['--test', ...nodeTests], { cwd: __dirname, stdio: 'inherit' })
  if (run.status !== 0) failed++
}
process.exit(failed ? 1 : 0)

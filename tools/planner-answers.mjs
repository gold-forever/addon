#!/usr/bin/env node
// The site's planner's answers on the shared fixture (tests/fixtures/skillPlan.audit.fixture.json, a copy of
// gold-forever's frontend/src/features/characters/domain/skillPlan.audit.fixture.json), which
// tests/plannerfixture_test.lua holds the addon's Lua planner to: every guide profession from a new character on
// both routes, and each start below. It builds the site's planner script from a gold-forever checkout into a
// temporary folder (that checkout is only read) and writes tests/fixtures/planner_answers.json.
//
//   node tools/planner-answers.mjs [--site ../gold-forever]   # default: gold-forever beside this repository's main checkout
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFileSync, spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

const repo = path.join(path.dirname(fileURLToPath(import.meta.url)), '..')
const fixture = path.join(repo, 'tests', 'fixtures', 'skillPlan.audit.fixture.json')
const out = path.join(repo, 'tests', 'fixtures', 'planner_answers.json')
const at = process.argv.indexOf('--site')
const common = String(execFileSync('git', ['rev-parse', '--git-common-dir'], { cwd: repo })).trim()
const site = at >= 0 ? path.resolve(process.argv[at + 1]) : path.join(path.dirname(path.resolve(repo, common)), '..', 'gold-forever')
const frontend = path.join(site, 'frontend')

// A character part way up: the recipes a new one knows (guidePlan.ts newCharacter) and those its own plan from 1
// learned below `from`, capped at `cap`.
const STARTS = [
  [171, 120, 150], [171, 230, 300], [164, 160, 225], [165, 100, 150], [197, 75, 75], [197, 210, 225],
]

const build = fs.mkdtempSync(path.join(os.tmpdir(), 'gf-planner-'))
try {
  const vite = spawnSync('npx', ['vite', 'build', '-c', 'vite.planner.config.ts', '--outDir', build, '--emptyOutDir'], { cwd: frontend, encoding: 'utf8' })
  if (vite.status !== 0) throw new Error(`building the site's planner failed:\n${vite.stdout}${vite.stderr}`)
  const script = path.join(build, 'skill-planner.mjs')
  const input = fs.readFileSync(fixture, 'utf8')
  const run = (args, stdin) => {
    const r = spawnSync('node', ['--no-warnings', script, ...args], { input: stdin, encoding: 'utf8', maxBuffer: 256 << 20 })
    if (r.status !== 0) throw new Error(`skill-planner.mjs ${args.join(' ')}: ${r.stderr}`)
    return JSON.parse(r.stdout)
  }
  const guides = run(['--input'], input)
  const data = JSON.parse(input)
  const starts = STARTS.map(([skillLine, from, cap]) => {
    const own = data.recipes.filter((r) => r.skillLine === skillLine)
    const known = new Set(own.filter((r) => r.source === 'unknown' && !r.teachingItem && (data.ranks[r.id]?.yellow ?? Infinity) <= 40).map((r) => r.id))
    const plan = guides.plans.find((p) => p.route === 'auction' && p.steps.length > 0 && own.some((r) => r.id === p.steps[0].recipeId))
    for (const s of plan.steps) if (s.from < from && (s.learn || s.buy)) known.add(s.recipeId)
    return { key: `${skillLine}-${from}`, skillLine, from, cap, known: [...known].sort((a, b) => a - b) }
  })
  const characters = run(['--starts'], JSON.stringify({ starts, input: data }))
  const sha = String(execFileSync('git', ['rev-parse', '--short', 'HEAD'], { cwd: site })).trim()
  fs.writeFileSync(out, `${JSON.stringify({ source: `gold-forever ${sha}, frontend skill-planner.mjs on skillPlan.audit.fixture.json`, guides: guides.plans, starts, characters: characters.starts }, null, 0)}\n`)
  console.log(`${path.relative(repo, out)}: ${guides.plans.length} guide plans, ${characters.starts.length} starts, from gold-forever ${sha}`)
} finally {
  fs.rmSync(build, { recursive: true, force: true })
}

// tools/release-schema-gate.mjs: an addon release stops when the live server cannot read the save schema it writes.
import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { gate } from '../tools/release-schema-gate.mjs'

const script = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'tools', 'release-schema-gate.mjs')
const schemaLua = (n) => `local _, ns = ...\n\n-- The save's shape.\nns.SCHEMA = ${n}\n`
const health = (fields) => JSON.stringify({ status: 'ok', ...fields })

test('the same schema on both sides passes', () => {
  const verdict = gate(schemaLua(17), health({ supportedSaveSchema: 17 }))
  assert.equal(verdict.ok, true)
  assert.equal(verdict.message, 'the server reads save schema 17; this addon writes 17')
})

test('an older addon schema passes', () => {
  assert.equal(gate(schemaLua(16), health({ supportedSaveSchema: 17 })).ok, true)
})

test('a newer addon schema fails: deploy the server first', () => {
  assert.deepEqual(gate(schemaLua(18), health({ supportedSaveSchema: 17 })),
    { ok: false, message: 'the server reads save schema 17; this addon writes 18: deploy the server first' })
})

test('a health answer without supportedSaveSchema fails', () => {
  const verdict = gate(schemaLua(17), health({}))
  assert.equal(verdict.ok, false)
  assert.match(verdict.message, /no supportedSaveSchema/)
  assert.equal(gate(schemaLua(17), health({ supportedSaveSchema: '17' })).ok, false)
})

test('a health answer that is not JSON fails', () => {
  assert.match(gate(schemaLua(17), '<html>502</html>').message, /not JSON/)
})

test('a Schema.lua without ns.SCHEMA fails', () => {
  const verdict = gate('local _, ns = ...\nns.OTHER = 3\n', health({ supportedSaveSchema: 17 }))
  assert.equal(verdict.ok, false)
  assert.match(verdict.message, /no ns\.SCHEMA/)
})

test('the command exits 1 on a newer schema and 0 on an equal one, and 1 when the health cannot be read', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gf-schema-gate-'))
  try {
    const schema = path.join(dir, 'Schema.lua')
    const json = path.join(dir, 'health.json')
    fs.writeFileSync(json, health({ supportedSaveSchema: 17 }))
    const run = (...args) => spawnSync(process.execPath, [script, '--schema', schema, ...args], { env: { ...process.env, GITHUB_ACTIONS: '' } })
    fs.writeFileSync(schema, schemaLua(17))
    assert.equal(run('--health', json).status, 0)
    fs.writeFileSync(schema, schemaLua(18))
    const newer = run('--health', json)
    assert.equal(newer.status, 1)
    assert.match(String(newer.stderr), /reads save schema 17; this addon writes 18: deploy the server first/)
    const missing = run('--health', path.join(dir, 'none.json'))
    assert.equal(missing.status, 1)
    assert.match(String(missing.stderr), /health could not be read/)
  } finally {
    fs.rmSync(dir, { recursive: true, force: true })
  }
})

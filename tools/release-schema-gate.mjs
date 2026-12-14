#!/usr/bin/env node
// An addon release must not write a save the live server cannot read: the save schema the addon writes
// (GoldForever/Store/Schema.lua's ns.SCHEMA) must be at most the one the server accepts (the health endpoint's
// supportedSaveSchema). A server that cannot be reached, or does not say, fails too: a release never ships unverified.
//
//   node tools/release-schema-gate.mjs                                   # Schema.lua here, https://gold-forever.app's health
//   node tools/release-schema-gate.mjs --schema <Schema.lua> --health <URL or saved JSON file>
//
// Run first in addon-release.yml; snapshot builds do not run it.
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const repo = path.join(path.dirname(fileURLToPath(import.meta.url)), '..')
export const HEALTH_URL = 'https://gold-forever.app/api/v1/health'

// The schema a Schema.lua writes, or null when it says none.
export function addonSchema(text) {
  const match = /^\s*ns\.SCHEMA\s*=\s*(\d+)\s*(?:--.*)?$/m.exec(text)
  return match ? Number(match[1]) : null
}

// The verdict on a Schema.lua's text and the health endpoint's JSON text: { ok, message }.
export function gate(schemaText, healthText) {
  const writes = addonSchema(schemaText)
  if (writes === null) return { ok: false, message: 'Schema.lua has no ns.SCHEMA = <number>: the save schema this addon writes is unknown' }
  let health
  try {
    health = JSON.parse(healthText)
  } catch {
    return { ok: false, message: 'the server\'s health answer is not JSON: the save schema it reads is unknown' }
  }
  const reads = health?.supportedSaveSchema
  if (!Number.isInteger(reads)) return { ok: false, message: 'the server\'s health answer has no supportedSaveSchema: the save schema it reads is unknown' }
  if (writes > reads) return { ok: false, message: `the server reads save schema ${reads}; this addon writes ${writes}: deploy the server first` }
  return { ok: true, message: `the server reads save schema ${reads}; this addon writes ${writes}` }
}

async function readHealth(from) {
  if (!/^https?:\/\//.test(from)) return fs.readFileSync(from, 'utf8')
  const response = await fetch(from, { signal: AbortSignal.timeout(20000) })
  if (!response.ok) throw new Error(`HTTP ${response.status}`)
  return response.text()
}

async function main() {
  const option = (flag, fallback) => {
    const at = process.argv.indexOf(flag)
    return at < 0 ? fallback : process.argv[at + 1]
  }
  const schemaPath = option('--schema', path.join(repo, 'GoldForever', 'Store', 'Schema.lua'))
  const healthFrom = option('--health', HEALTH_URL)
  let healthText
  try {
    healthText = await readHealth(healthFrom)
  } catch (error) {
    return fail(`the server's health could not be read from ${healthFrom} (${error.message}): the save schema it reads is unknown`)
  }
  let schemaText
  try {
    schemaText = fs.readFileSync(schemaPath, 'utf8')
  } catch (error) {
    return fail(`${schemaPath} could not be read (${error.message})`)
  }
  const verdict = gate(schemaText, healthText)
  if (!verdict.ok) return fail(verdict.message)
  console.log(`✓ ${verdict.message}`)
}

function fail(message) {
  console.error(process.env.GITHUB_ACTIONS ? `::error::${message}` : `✗ ${message}`)
  process.exitCode = 1
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) await main()

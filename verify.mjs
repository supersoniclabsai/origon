#!/usr/bin/env node
// Independent, offline verification of Origon/1 JSON and signed text.
// Usage: node verify.mjs path/to/record.json [expected-public-key-in-base64]
import { createHash, createPublicKey, verify } from 'node:crypto'
import { readFileSync, existsSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { execFileSync } from 'node:child_process'
import assert from 'node:assert/strict'
const hash = bytes => createHash('sha256').update(bytes).digest('hex')
const b64 = s => {
  assert.equal(typeof s, 'string')
  const b = Buffer.from(s, 'base64')
  assert.equal(b.toString('base64'), s, 'Invalid base64')
  return b
}
function checker(pk, expected) {
  if (expected) assert.equal(pk, expected, 'Unexpected public key')
  assert.equal(b64(pk).length, 32, 'Invalid key length')
  const key = createPublicKey({format:'jwk',key:{kty:'OKP',crv:'Ed25519',x:b64(pk).toString('base64url')}})
  return (s,sig) => assert.ok(verify(null, Buffer.from(s), key, b64(sig)), 'Invalid signature')
}
function timestamp(stamp,digest) {
  const dir = mkdtempSync(join(tmpdir(),'origon-'))
  try {
    const openssl = process.env.OPENSSL || (existsSync('/opt/homebrew/bin/openssl') ? '/opt/homebrew/bin/openssl' : 'openssl')
    const ca = fileURLToPath(new URL('Resources/freetsa.pem', import.meta.url))
    const file = join(dir,'tsr')
    const response=b64(stamp)
    assert.ok(response.length<=65536)
    writeFileSync(file,response,{mode:0o600})
    const run = args => execFileSync(openssl,['ts',...args],{encoding:'utf8',timeout:8000,stdio:['ignore','pipe','pipe']})
    run(['-verify','-in',file,'-digest',digest,'-CAfile',ca])
    const text = run(['-reply','-in',file,'-text'])
    assert.match(text,/Hash Algorithm: sha256/i)
    console.log('Verified FreeTSA timestamp',text.match(/Time stamp: (.*)/)?.[1])
  } finally {rmSync(dir,{recursive:true,force:true})}
}
function checkFile(source,expected) {
  const root=JSON.parse(source)
  if ('payload' in root) {
    assert.deepEqual(Object.keys(root).sort(), ['payload','signature'])
    const data=JSON.parse(root.payload)
    assert.equal(data.format,'origon-receipt/1')
    assert.match(data.head,/^[0-9a-f]{64}$/)
    checker(data.publicKey,expected)(root.payload,root.signature)
    if(data.stamp!==undefined) timestamp(data.stamp,data.head)
    console.log('Valid receipt.',data.events,'event(s). Last hash',data.head)
    return data.publicKey
  }
  const {format,publicKey,events,seal,...extra}=JSON.parse(source)
  assert.equal(format,'origon/1')
  assert.deepEqual(extra,{})
  assert.ok(Array.isArray(events) && events.length>0)
  const sig=checker(publicKey,expected)
  sig('origon/1\n'+publicKey+'\n'+events.map(e=>e.hash+' '+(e.stamp??'-')).join('\n'),seal)
  let previous='', first
  for (const [i,e] of events.entries()){
    const {payload,signature,hash:digest,stamp,promptSignature,...other}=e
    assert.deepEqual(other,{})
    assert.equal(typeof payload,'string')
    sig(payload,signature)
    assert.equal(digest,hash(Buffer.concat([b64(signature),Buffer.from(payload)])))
    const row=JSON.parse(payload)
    first??=row
    assert.equal(row.version,1)
    assert.equal(row.previous,previous)
    assert.equal(row.index,i)
    for (const k of ['id','title','owner','notice','license','provider','model']) assert.equal(row[k],first[k])
    if (first.type==='prompt') assert.equal(row.type,i%2===0?'prompt':'answer')
    else assert.ok(events.length===1 && ['note','import','copy'].includes(row.type))
    if (['copy','prompt'].includes(row.type)){
      const marker='OG1-'+digest.substring(0,32).toUpperCase()
      sig(row.text+'\n\n[Origon '+marker+']\nFor '+row.provider+'\n'+row.notice+'\nPublic key '+publicKey,promptSignature)
      console.log('Signed prompt',marker)
    }else assert.equal(promptSignature,undefined)
    if (stamp!==undefined) timestamp(stamp,digest)
    previous=digest
  }
  console.log('Valid record.',events.length,'event(s). Last hash',previous)
  return publicKey
}
function checkText(source,expected) {
  const s=source.replace(/\r\n/g,'\n')
  const m=s.match(/^([\s\S]*\n\n\[Origon (OG1-[A-F0-9]{32})\]\nFor [\s\S]*\nPublic key ([A-Za-z0-9+\/=]+))\nEd25519 ([A-Za-z0-9+\/=]+)\n\[\/Origon\]$/)
  assert.ok(m,'Incomplete prompt footer')
  checker(m[3],expected)(m[1],m[4])
  console.log('Valid signed prompt.',m[2])
  return m[3]
}
try {
  const [filename,expected] = process.argv.slice(2)
  assert.ok(filename,'Usage: node verify.mjs <record.json, receipt.json or prompt.txt> [expectedPublicKey]')
  const source=readFileSync(filename,'utf8')
  const key=source.endsWith('[/Origon]')?checkText(source,expected):checkFile(source,expected)
  console.log('Public key',key)
  if(!expected)console.log('Check this key through a separate trusted channel.')
} catch(e) {
  console.error('Verification failed.',String(e.message).split('\n')[0].slice(0,180))
  process.exitCode=1
}

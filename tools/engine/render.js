// Draws build/run.json (tools/engine/run.sh) as pictures: node render.js <folder> <scale> [frames…]
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path')
const root = path.join(__dirname, '../..'), [, , folder, scale, ...only] = process.argv
const types = { '.html': 'text/html', '.json': 'application/json', '.ttf': 'font/ttf', '.png': 'image/png' }
const server = http.createServer((q, r) => { const f = path.join(root, path.normalize(q.url.split('?')[0])); fs.readFile(f, (e, d) => { r.writeHead(e ? 404 : 200, { 'content-type': types[path.extname(f)] || 'text/plain' }); r.end(d) }) })
server.listen(0, async () => {
  fs.mkdirSync(folder, { recursive: true })
  const browser = await chromium.launch(), at = `http://localhost:${server.address().port}/tools/engine/render.html?d=${scale}`
  const open = async () => { const p = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: +scale }); p.on('pageerror', e => console.log(e.message)); await p.goto(at); await p.waitForFunction(() => document.title == 'ok'); return p }
  const first = await open(), all = only.length ? only.map(Number) : [...Array(await first.evaluate(() => R.frames.length)).keys()]
  const pages = [first, ...await Promise.all([1, 2, 3, 4, 5].map(open))]
  await Promise.all(pages.map(async (p, w) => { for (let i = w; i < all.length; i += pages.length) { await p.evaluate(n => show(n), all[i]); await p.screenshot({ path: `${folder}/${String(all[i]).padStart(4, '0')}.jpg`, type: 'jpeg', quality: 92 }) } }))
  await browser.close(); server.close()
})

const { chromium } = require('playwright');
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFile } = require('node:fs/promises');
const { pathToFileURL } = require('node:url');
const path = require('node:path');
test('generated LUT matches the included mono cube at all eight corners, except the chosen hue', async () => {
  const browser=await chromium.launch();
  try {
    const page=await browser.newPage({offline:true,locale:'ja',viewport:{width:320,height:720}});
    page.setDefaultTimeout(4000);
    const errors=[];
    page.on('pageerror',e=>errors.push(e.message));
    await page.goto(pathToFileURL(path.join(__dirname,'../tools/keep-color.html')).href);
    const download=async()=>{
      const [d]=await Promise.all([page.waitForEvent('download'),page.click('#save')]);
      const [header,...data]=(await readFile(await d.path(),'utf8')).trim().split('\n');
      assert.equal(header,'LUT_3D_SIZE 17');
      assert.equal(data.length,4913);
      const rows=data.map(s=>s.split(' ').map(Number));
      for(const row of rows)assert.ok(row.length===3&&row.every(v=>v>=0&&v<=1));
      return rows;
    };
    await page.fill('#color','#ff0000');
    const mono=(await readFile(path.join(__dirname,'../example/assets/luts/mono.cube'),'utf8')).trim().split('\n').slice(1);
    const rows=await download();
    for (let k=0;k<8;k++){
      const i=16*((k&1)+17*((k>>1)&1)+289*(k>>2));
      assert.deepEqual(rows[i],k===1?[1,0,0]:mono[k].split(' ').map(Number));
    }
    await page.click('#lang');
    assert.equal(await page.locator('html').getAttribute('lang'),'en');
    await page.click('#mono');
    const gray=await download();
    assert.deepEqual(gray[16],[0.2126,0.2126,0.2126]);
    await page.locator('#scene').click({position:{x:10,y:10}});
    assert.equal(await page.isChecked('#mono'),false);
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    assert.deepEqual(errors,[]);
  }finally{await browser.close()}
});

test('a three-frame strip keeps both ends and ignores the margins', async () => {
  const browser=await chromium.launch();
  try {
    const page=await browser.newPage({offline:true,locale:'en',viewport:{width:320,height:720}});
    page.setDefaultTimeout(4000);
    await page.goto(pathToFileURL(path.join(__dirname,'../tools/keep-color.html')).href);
    const png=await page.evaluate(()=>{
      const strip=document.createElement('canvas');
      strip.width=1500;strip.height=442;
      const ctx=strip.getContext('2d');
      for(const [index,colour] of ['#ff0000','#00ff00','#0000ff'].entries()){
        ctx.fillStyle=colour;
        ctx.fillRect(index*500,0,500,442);
      }
      return strip.toDataURL().split(',')[1];
    });
    await page.locator('summary').click();
    await page.setInputFiles('#photo',{name:'moments.png',mimeType:'image/png',buffer:Buffer.from(png,'base64')});
    await page.waitForSelector('canvas[aria-label^="Full still"]');
    const tap=async(x,y,colour)=>{
      await page.locator('#scene').click({position:{x,y}});
      assert.equal(await page.inputValue('#color'),colour);
    };
    await tap(6,70,'#ff0000');
    await tap(144,70,'#00ff00');
    await tap(281,70,'#0000ff');
    await tap(144,6,'#0000ff');
    await page.click('#restore');
    assert.match(await page.locator('#scene').getAttribute('aria-label'), /train by the sea/);
    await tap(144,6,'#a1cdd0');
  }finally{await browser.close()}
});

test('opposite masks preserve complementary chroma at all grid points', async t => {
  const browser=await chromium.launch();
  t.after(()=>browser.close());
  const page=await browser.newPage({offline:true,locale:'en',viewport:{width:320,height:720}});
  await page.goto(pathToFileURL(path.join(__dirname,'../tools/keep-color.html')).href);
  async function rows(){
    const [file]=await Promise.all([page.waitForEvent('download'),page.click('#save')]);
    return (await readFile(await file.path(),'utf8')).trim().split('\n').slice(1).map(r=>r.split(' ').map(Number));
  }
  await page.fill('#color','#ff0000');
  const keep=await rows();
  await page.check('#invert');
  const omit=await rows();
  assert.deepEqual(omit[16],[.2126,.2126,.2126]);
  assert.deepEqual(omit[16*289],[0,0,1]);
  await page.check('#mono');
  assert.ok(await page.isDisabled('#invert'));
  const grey=await rows();
  for(let i=0;i<4913;i++)for(let c=0;c<3;c++){
    const original=(Math.floor(i/17**c)%17)/16;
    assert.ok(Math.abs(keep[i][c]+omit[i][c]-grey[i][c]-original)<.000002);
  }
  await page.click('#restore');
  assert.equal(await page.isChecked('#invert'),false);
  assert.equal(await page.isDisabled('#radius'),false);
  await page.click('#lang');
  assert.match(await page.innerText('#save'),/残す · \.cube を保存/);
  assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
});

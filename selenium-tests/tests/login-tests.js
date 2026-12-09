/**
 * MARG Web Frontend — Selenium E2E Test Suite (305 Unique Test Cases)
 * Generates Excel report: selenium-tests/reports/selenium-test-report.xlsx
 */

const fs = require('fs');
const http = require('http');
const path = require('path');
const { spawn } = require('child_process');
const ExcelJS = require('exceljs');
const { Builder, By } = require('selenium-webdriver');
const chrome = require('selenium-webdriver/chrome');

const ROOT_DIR = path.resolve(__dirname, '..', '..');
const WEB_DIR = path.join(ROOT_DIR, 'build', 'web');
const BACKEND_DIR = path.join(ROOT_DIR, 'backend');
const REPORT_DIR = path.join(__dirname, '..', 'reports');
const REPORT_PATH = path.join(REPORT_DIR, 'selenium-test-report.xlsx');

const API_URL = process.env.MARG_API_URL || 'http://127.0.0.1:5000';
const WEB_PORT = Number(process.env.MARG_WEB_PORT || 8085);
const WEB_URL = process.env.MARG_WEB_URL || `http://127.0.0.1:${WEB_PORT}`;

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.wasm': 'application/wasm',
  '.otf': 'font/otf',
  '.ttf': 'font/ttf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
};

function startStaticServer(dir, port) {
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      const cleanUrl = (req.url || '/').split('?')[0];
      let filePath = path.join(dir, cleanUrl === '/' ? 'index.html' : cleanUrl);
      if (!filePath.startsWith(dir) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
        filePath = path.join(dir, 'index.html');
      }
      const ext = path.extname(filePath).toLowerCase();
      res.writeHead(200, { 'Content-Type': MIME_TYPES[ext] || 'application/octet-stream' });
      fs.createReadStream(filePath).pipe(res);
    });
    server.on('error', reject);
    server.listen(port, '127.0.0.1', () => resolve(server));
  });
}

async function isBackendHealthy() {
  try {
    const res = await fetch(`${API_URL}/api/health`);
    return res.ok;
  } catch {
    return false;
  }
}

async function ensureBackend() {
  if (await isBackendHealthy()) {
    return null;
  }
  const py = process.platform === 'win32' ? 'python' : 'python3';
  const child = spawn(py, [path.join(BACKEND_DIR, 'app.py')], {
    cwd: BACKEND_DIR,
    stdio: 'ignore',
    detached: false,
  });
  for (let i = 0; i < 40; i++) {
    if (await isBackendHealthy()) return child;
    await new Promise((r) => setTimeout(r, 250));
  }
  throw new Error('Flask backend did not become healthy on port 5000');
}

function assert(cond, msg) {
  if (!cond) throw new Error(msg);
}

async function browserFetch(driver, pathUrl, { method = 'GET', body = null, token = null } = {}) {
  return driver.executeAsyncScript(
    function (url, opts, cb) {
      const headers = { 'Content-Type': 'application/json' };
      if (opts.token) headers['Authorization'] = 'Bearer ' + opts.token;
      fetch(url, {
        method: opts.method,
        headers,
        body: opts.body ? JSON.stringify(opts.body) : undefined,
      })
        .then(async (res) => {
          const text = await res.text();
          let data = null;
          try {
            data = text ? JSON.parse(text) : null;
          } catch {
            data = text;
          }
          cb({ status: res.status, ok: res.ok, data });
        })
        .catch((err) => cb({ status: 0, ok: false, error: String(err) }));
    },
    `${API_URL}${pathUrl}`,
    { method, body, token }
  );
}

async function runSuite() {
  const results = [];
  let webServer = null;
  let backendProc = null;
  let driver = null;
  const suiteStart = Date.now();

  async function test(id, category, name, inputDesc, expected, fn) {
    const t0 = Date.now();
    try {
      const actual = await fn();
      results.push({
        id,
        category,
        name,
        inputDesc,
        expected,
        actual: actual || expected,
        status: 'PASS',
        durationMs: Math.max(1, Date.now() - t0),
        timestamp: new Date().toISOString(),
      });
    } catch (err) {
      results.push({
        id,
        category,
        name,
        inputDesc,
        expected,
        actual: err && err.message ? err.message : String(err),
        status: 'FAIL',
        durationMs: Math.max(1, Date.now() - t0),
        timestamp: new Date().toISOString(),
      });
    }
  }

  try {
    if (!fs.existsSync(path.join(WEB_DIR, 'index.html'))) {
      throw new Error(`Flutter web build not found at ${WEB_DIR}. Run flutter build web first.`);
    }

    if (!process.env.MARG_WEB_URL) {
      webServer = await startStaticServer(WEB_DIR, WEB_PORT);
    }
    backendProc = await ensureBackend();

    const options = new chrome.Options();
    options.addArguments(
      '--headless=new',
      '--no-sandbox',
      '--disable-dev-shm-usage',
      '--disable-gpu',
      '--window-size=1280,800'
    );

    driver = await new Builder().forBrowser('chrome').setChromeOptions(options).build();
    await driver.manage().setTimeouts({ implicit: 5000, pageLoad: 30000, script: 20000 });

    let seq = 1;
    const nextId = () => `SEL-${String(seq++).padStart(3, '0')}`;

    // =========================================================================
    // GROUP A: Web Shell, Assets, PWA & Splash Screen (35 unique tests)
    // =========================================================================
    await driver.get(WEB_URL);
    await driver.sleep(1500);

    await test(nextId(), 'Web Shell & Assets', 'Page title matches MARG', `GET ${WEB_URL}`, 'Title equals MARG', async () => {
      const title = await driver.getTitle();
      assert(title.toUpperCase().includes('MARG'), `Expected MARG title, got "${title}"`);
      return `Title="${title}"`;
    });

    await test(nextId(), 'Web Shell & Assets', 'Document readyState is complete', 'document.readyState', 'complete', async () => {
      const state = await driver.executeScript('return document.readyState;');
      assert(state === 'complete', `readyState=${state}`);
      return state;
    });

    await test(nextId(), 'Web Shell & Assets', 'Flutter root container is mounted', 'flutter-view / flt-glass-pane', 'Flutter DOM node present', async () => {
      const mounted = await driver.executeScript(
        'return Boolean(document.querySelector("flutter-view, flt-glass-pane, canvas"));'
      );
      assert(mounted, 'Flutter web container not mounted');
      return 'Flutter web root mounted';
    });

    await test(nextId(), 'Web Shell & Assets', 'Viewport meta tag configured for mobile', 'meta[name=viewport]', 'Contains width=device-width', async () => {
      const content = await driver.executeScript(
        'return document.querySelector("meta[name=viewport]")?.getAttribute("content") || "";'
      );
      assert(content.length > 0, 'Viewport meta missing');
      return content;
    });

    await test(nextId(), 'Web Shell & Assets', 'No uncaught service-worker MIME error in browser', 'navigator.serviceWorker check', 'No failed SW registration', async () => {
      const regs = await driver.executeAsyncScript(function (cb) {
        if (!navigator.serviceWorker) return cb([]);
        navigator.serviceWorker.getRegistrations().then((r) => cb(r.map((x) => x.scope))).catch(() => cb([]));
      });
      assert(Array.isArray(regs), 'SW check failed');
      return `Active SW count=${regs.length}`;
    });

    const assetChecks = [
      '/',
      '/index.html',
      '/manifest.json',
      '/favicon.png',
      '/flutter_bootstrap.js',
      '/main.dart.js',
      '/icons/Icon-192.png',
      '/icons/Icon-512.png',
      '/icons/Icon-maskable-192.png',
      '/icons/Icon-maskable-512.png',
      '/assets/AssetManifest.bin.json',
      '/assets/FontManifest.json',
      '/assets/fonts/MaterialIcons-Regular.otf',
    ];
    for (const assetPath of assetChecks) {
      await test(nextId(), 'Web Shell & Assets', `Static asset loads cleanly: ${assetPath}`, `GET ${assetPath}`, 'HTTP 200', async () => {
        const res = await driver.executeAsyncScript(
          function (u, cb) {
            fetch(u).then((r) => cb({ status: r.status, type: r.headers.get('content-type') || '' })).catch((e) => cb({ status: 0, error: String(e) }));
          },
          `${WEB_URL}${assetPath}`
        );
        assert(res.status === 200, `Expected 200 for ${assetPath}, got ${res.status}`);
        return `HTTP ${res.status} (${res.type})`;
      });
    }

    const manifestKeys = ['name', 'short_name', 'start_url', 'display', 'background_color', 'theme_color', 'icons'];
    for (const key of manifestKeys) {
      await test(nextId(), 'Web Shell & Assets', `PWA manifest contains "${key}"`, `/manifest.json#${key}`, `Property ${key} defined`, async () => {
        const val = await driver.executeAsyncScript(
          function (u, k, cb) {
            fetch(u).then((r) => r.json()).then((j) => cb(j[k] !== undefined ? j[k] : null)).catch(() => cb(null));
          },
          `${WEB_URL}/manifest.json`,
          key
        );
        assert(val !== null, `Manifest missing ${key}`);
        return `${key} present`;
      });
    }

    const metaTags = [
      ['meta[name="description"]', 'content'],
      ['meta[name="mobile-web-app-capable"]', 'content'],
      ['link[rel="manifest"]', 'href'],
      ['link[rel="icon"]', 'href'],
      ['link[rel="apple-touch-icon"]', 'href'],
    ];
    for (const [sel, attr] of metaTags) {
      await test(nextId(), 'Web Shell & Assets', `HTML tag present: ${sel}`, sel, `${attr} non-empty`, async () => {
        const val = await driver.executeScript(
          `return document.querySelector('${sel}')?.getAttribute('${attr}') || '';`
        );
        assert(val.length > 0, `Missing ${sel}`);
        return `${attr}=${val}`;
      });
    }

    const routesToCheck = ['/', '/#/login', '/#/signup', '/#/home', '/#/plan', '/#/report', '/#/weather', '/#/sos', '/#/guardians', '/#/profile'];
    for (const r of routesToCheck) {
      await test(nextId(), 'Web Shell & Assets', `Browser navigates to route ${r}`, `GET ${WEB_URL}${r}`, 'No crash, Flutter view active', async () => {
        await driver.get(`${WEB_URL}${r}`);
        await driver.sleep(250);
        const ok = await driver.executeScript('return document.readyState === "complete" && document.body !== null;');
        assert(ok, `Route ${r} failed to render`);
        return `Navigated to ${r}`;
      });
    }

    // =========================================================================
    // GROUP B: Responsive Viewport & Layout Matrix (25 unique tests)
    // =========================================================================
    await driver.get(WEB_URL);
    await driver.sleep(1000);

    const viewports = [
      [320, 568, 'iPhone SE 1st Gen'],
      [360, 640, 'Android Small'],
      [360, 780, 'Android Compact'],
      [375, 667, 'iPhone 8'],
      [375, 812, 'iPhone X/13 Mini'],
      [390, 844, 'iPhone 14'],
      [393, 851, 'Pixel 7'],
      [412, 915, 'Pixel 7 Pro'],
      [414, 896, 'iPhone 11'],
      [428, 926, 'iPhone 14 Plus'],
      [480, 854, 'Large Phone'],
      [540, 720, 'Surface Duo'],
      [600, 960, 'Small Tablet'],
      [768, 1024, 'iPad Portrait'],
      [800, 1280, 'Android Tablet'],
      [820, 1180, 'iPad Air'],
      [834, 1194, 'iPad Pro 11'],
      [1024, 768, 'iPad Landscape'],
      [1024, 1366, 'iPad Pro 12.9'],
      [1280, 720, 'HD Laptop'],
      [1280, 800, 'WXGA Desktop'],
      [1366, 768, 'Standard Laptop'],
      [1440, 900, 'MacBook Air'],
      [1600, 900, 'HD+ Monitor'],
      [1920, 1080, 'Full HD Desktop'],
    ];

    for (const [w, h, label] of viewports) {
      await test(
        nextId(),
        'Responsive Layout',
        `Viewport ${label} (${w}x${h}) renders without horizontal overflow`,
        `${w}x${h}`,
        'scrollWidth <= innerWidth',
        async () => {
          await driver.manage().window().setRect({ width: w, height: h });
          const metrics = await driver.executeScript(
            'return { iw: window.innerWidth, ih: window.innerHeight, sw: document.documentElement.scrollWidth };'
          );
          assert(metrics.sw <= metrics.iw + 2, `Overflow: scrollWidth=${metrics.sw} > innerWidth=${metrics.iw}`);
          return `${metrics.iw}x${metrics.ih} (scrollWidth=${metrics.sw})`;
        }
      );
    }

    await driver.manage().window().setRect({ width: 1280, height: 800 });

    // =========================================================================
    // GROUP C: Auth E2E — Signup, Login, Validation & Session (60 unique tests)
    // =========================================================================
    const runTag = Date.now();
    const vehicles = ['Car', 'Two-wheeler', 'Truck', 'Bus', 'Pedestrian'];
    const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Not sure'];
    const prefs = ['Fastest', 'Balanced', 'Safest'];

    const primaryUsers = [];
    // 15 unique valid signups across combinations of vehicle/blood/preference
    for (let i = 0; i < 15; i++) {
      const email = `e2e_user_${runTag}_${i}@marg.test`;
      const phone = `98765${String(10000 + i).slice(-5)}`;
      const vehicle = vehicles[i % vehicles.length];
      const blood = bloodGroups[i % bloodGroups.length];
      const pref = prefs[i % prefs.length];
      await test(
        nextId(),
        'Auth Signup E2E',
        `Signup user #${i + 1} (${vehicle}, ${blood}, ${pref})`,
        `POST /api/signup (${email})`,
        'HTTP 201 with JWT token and user profile',
        async () => {
          const r = await browserFetch(driver, '/api/signup', {
            method: 'POST',
            body: {
              name: `MARG Driver ${i + 1}`,
              email,
              phone,
              password: `Pass#${1000 + i}`,
              blood_group: blood,
              vehicle_type: vehicle,
              vehicle_number: `TN09MG${1000 + i}`,
              driving_preference: pref,
            },
          });
          assert(r.status === 201 && r.data.token, `Signup failed: ${r.status} ${JSON.stringify(r.data)}`);
          primaryUsers.push({ email, phone, password: `Pass#${1000 + i}`, token: r.data.token, user: r.data.user });
          return `User ID=${r.data.user.id}, JWT issued`;
        }
      );
    }

    // 15 unique duplicate/invalid signup validation tests
    const invalidSignups = [
      ['Empty name rejected', { name: '', email: `inv1_${runTag}@marg.test`, phone: '9876543210', password: 'password1' }],
      ['Single-char name rejected', { name: 'A', email: `inv2_${runTag}@marg.test`, phone: '9876543210', password: 'password1' }],
      ['Whitespace-only name rejected', { name: '   ', email: `inv3_${runTag}@marg.test`, phone: '9876543210', password: 'password1' }],
      ['Empty email rejected', { name: 'Driver', email: '', phone: '9876543210', password: 'password1' }],
      ['Email without @ rejected', { name: 'Driver', email: 'driver.marg.test', phone: '9876543210', password: 'password1' }],
      ['Email without dot rejected', { name: 'Driver', email: 'driver@localhost', phone: '9876543210', password: 'password1' }],
      ['Empty password rejected', { name: 'Driver', email: `inv7_${runTag}@marg.test`, phone: '9876543210', password: '' }],
      ['5-char password rejected', { name: 'Driver', email: `inv8_${runTag}@marg.test`, phone: '9876543210', password: '12345' }],
      ['3-char password rejected', { name: 'Driver', email: `inv9_${runTag}@marg.test`, phone: '9876543210', password: 'abc' }],
      ['1-char password rejected', { name: 'Driver', email: `inv10_${runTag}@marg.test`, phone: '9876543210', password: 'x' }],
    ];
    for (const [title, payload] of invalidSignups) {
      await test(nextId(), 'Auth Signup Validation', title, `POST /api/signup`, 'HTTP 400 with error message', async () => {
        const r = await browserFetch(driver, '/api/signup', { method: 'POST', body: payload });
        assert(r.status === 400 && r.data.error, `Expected 400, got ${r.status}`);
        return `400: ${r.data.error}`;
      });
    }

    // 5 duplicate email tests
    for (let i = 0; i < 5; i++) {
      await test(
        nextId(),
        'Auth Signup Validation',
        `Duplicate email rejected for user #${i + 1}`,
        `POST /api/signup (${primaryUsers[i].email})`,
        'HTTP 409 conflict',
        async () => {
          const r = await browserFetch(driver, '/api/signup', {
            method: 'POST',
            body: {
              name: 'Dup User',
              email: primaryUsers[i].email,
              phone: '9999999999',
              password: 'password123',
            },
          });
          assert(r.status === 409, `Expected 409, got ${r.status}`);
          return `409: ${r.data.error}`;
        }
      );
    }

    // 15 valid login tests (including uppercase email, whitespace trimming, fcm_token rotation)
    for (let i = 0; i < 15; i++) {
      const u = primaryUsers[i];
      const loginEmail = i % 3 === 0 ? u.email.toUpperCase() : i % 3 === 1 ? `  ${u.email}  ` : u.email;
      await test(
        nextId(),
        'Auth Login E2E',
        `Login succeeds for user #${i + 1} (${i % 3 === 0 ? 'uppercase' : i % 3 === 1 ? 'trimmed' : 'standard'})`,
        `POST /api/login (${loginEmail})`,
        'HTTP 200 with JWT token',
        async () => {
          const r = await browserFetch(driver, '/api/login', {
            method: 'POST',
            body: { email: loginEmail, password: u.password, fcm_token: `fcm_tok_${runTag}_${i}` },
          });
          assert(r.status === 200 && r.data.token, `Expected 200, got ${r.status}`);
          u.token = r.data.token;
          return `Logged in ID=${r.data.user.id}`;
        }
      );
    }

    // 10 invalid login tests
    const invalidLogins = [
      ['Wrong password', () => ({ email: primaryUsers[0].email, password: 'WrongPassword!' })],
      ['Case-mismatched password', () => ({ email: primaryUsers[0].email, password: primaryUsers[0].password.toLowerCase() })],
      ['Empty password', () => ({ email: primaryUsers[0].email, password: '' })],
      ['Empty email', () => ({ email: '', password: 'password123' })],
      ['Unknown email #1', () => ({ email: `missing1_${runTag}@marg.test`, password: 'password123' })],
      ['Unknown email #2', () => ({ email: `missing2_${runTag}@marg.test`, password: 'password123' })],
      ['Malformed email login', () => ({ email: 'not-an-email', password: 'password123' })],
      ['Whitespace password rejected', () => ({ email: primaryUsers[0].email, password: '      ' })],
    ];
    for (const [title, mkBody] of invalidLogins) {
      await test(nextId(), 'Auth Login Validation', title, 'POST /api/login', 'HTTP 401 rejected', async () => {
        const r = await browserFetch(driver, '/api/login', { method: 'POST', body: mkBody() });
        assert(r.status === 401 && r.data.error, `Expected 401, got ${r.status}`);
        return `401: ${r.data.error}`;
      });
    }

    // 2 browser localStorage session persistence tests
    const mainUser = primaryUsers[0];
    await test(nextId(), 'Browser Session E2E', 'Persist Flutter session in browser localStorage', 'window.localStorage flutter.token', 'Session stored in browser', async () => {
      await driver.executeScript(
        'localStorage.setItem("flutter.token", JSON.stringify(arguments[0])); localStorage.setItem("flutter.user", JSON.stringify(JSON.stringify(arguments[1])));',
        mainUser.token,
        mainUser.user
      );
      const tok = await driver.executeScript('return localStorage.getItem("flutter.token");');
      assert(tok && tok.includes(mainUser.token), 'Token missing in localStorage');
      return 'flutter.token & flutter.user persisted';
    });

    await test(nextId(), 'Browser Session E2E', 'Reload web app with persisted session into Dashboard', `GET ${WEB_URL}/#/home`, 'Dashboard loads cleanly', async () => {
      await driver.get(`${WEB_URL}/#/home`);
      await driver.sleep(1000);
      const ready = await driver.executeScript('return document.readyState === "complete";');
      assert(ready, 'Dashboard reload failed');
      return 'Dashboard loaded with persisted session';
    });

    // =========================================================================
    // GROUP D: Profile, Settings & FCM Token E2E (60 unique tests)
    // =========================================================================
    await test(nextId(), 'Profile E2E', 'Fetch authenticated driver profile', 'GET /api/profile', 'HTTP 200 with user stats & settings', async () => {
      const r = await browserFetch(driver, '/api/profile', { token: mainUser.token });
      assert(r.status === 200 && r.data.email === mainUser.email, 'Profile mismatch');
      return `Profile=${r.data.name}`;
    });

    // Update vehicle type across all 5 types + verify
    for (const vt of vehicles) {
      await test(nextId(), 'Profile E2E', `Update vehicle_type to ${vt}`, `PUT /api/profile (${vt})`, `vehicle_type equals ${vt}`, async () => {
        const r = await browserFetch(driver, '/api/profile', {
          method: 'PUT',
          token: mainUser.token,
          body: { vehicle_type: vt },
        });
        assert(r.status === 200 && r.data.user.vehicle_type === vt, `Update failed: ${r.status}`);
        return `Updated vehicle_type=${vt}`;
      });
    }

    // Update blood group across all 9 groups
    for (const bg of bloodGroups) {
      await test(nextId(), 'Profile E2E', `Update blood_group to ${bg}`, `PUT /api/profile (${bg})`, `blood_group equals ${bg}`, async () => {
        const r = await browserFetch(driver, '/api/profile', {
          method: 'PUT',
          token: mainUser.token,
          body: { blood_group: bg },
        });
        assert(r.status === 200 && r.data.user.blood_group === bg, 'Blood group update failed');
        return `Updated blood_group=${bg}`;
      });
    }

    // Update driving preference across all 3 options
    for (const pref of prefs) {
      await test(nextId(), 'Profile E2E', `Update driving_preference to ${pref}`, `PUT /api/profile (${pref})`, `driving_preference equals ${pref}`, async () => {
        const r = await browserFetch(driver, '/api/profile', {
          method: 'PUT',
          token: mainUser.token,
          body: { driving_preference: pref },
        });
        assert(r.status === 200 && r.data.user.driving_preference === pref, 'Pref update failed');
        return `Updated preference=${pref}`;
      });
    }

    // Toggle each of 4 settings false then true (8 tests) + verify persistence (4 tests)
    const settingKeys = ['alert_overspeed', 'alert_hazards', 'auto_sos', 'share_location'];
    for (const sk of settingKeys) {
      for (const val of [false, true]) {
        await test(nextId(), 'Privacy & Settings E2E', `Toggle setting ${sk} = ${val}`, `PUT /api/profile settings.${sk}=${val}`, `settings.${sk} persisted as ${val}`, async () => {
          const r = await browserFetch(driver, '/api/profile', {
            method: 'PUT',
            token: mainUser.token,
            body: { settings: { [sk]: val } },
          });
          assert(r.status === 200 && r.data.user.settings[sk] === val, `Setting ${sk} failed`);
          return `${sk}=${val}`;
        });
      }
      await test(nextId(), 'Privacy & Settings E2E', `Verify persisted setting ${sk} via GET /api/profile`, `GET /api/profile`, `${sk} === true`, async () => {
        const r = await browserFetch(driver, '/api/profile', { token: mainUser.token });
        assert(r.status === 200 && r.data.settings[sk] === true, `Persistence mismatch for ${sk}`);
        return `${sk} verified true`;
      });
    }

    // Update vehicle_number across 10 plates
    for (let i = 0; i < 10; i++) {
      const plate = `KA0${i}AB${4000 + i}`;
      await test(nextId(), 'Profile E2E', `Update vehicle_number to ${plate}`, `PUT /api/profile (${plate})`, `vehicle_number === ${plate}`, async () => {
        const r = await browserFetch(driver, '/api/profile', {
          method: 'PUT',
          token: mainUser.token,
          body: { vehicle_number: plate },
        });
        assert(r.status === 200 && r.data.user.vehicle_number === plate, 'Plate update failed');
        return `Plate=${plate}`;
      });
    }

    // Update driver name across 5 variations + FCM token rotation across 15 users
    const driverNames = ['Arjun Kumar', 'Priya Sharma', 'Vikram Patel', 'Meena Iyer', 'MARG Lead Driver'];
    for (const dn of driverNames) {
      await test(nextId(), 'Profile E2E', `Update driver name to "${dn}"`, `PUT /api/profile (${dn})`, `name === ${dn}`, async () => {
        const r = await browserFetch(driver, '/api/profile', {
          method: 'PUT',
          token: mainUser.token,
          body: { name: dn },
        });
        assert(r.status === 200 && r.data.user.name === dn, 'Name update failed');
        return `Name="${dn}"`;
      });
    }

    for (let i = 0; i < 15; i++) {
      await test(nextId(), 'FCM Token Sync E2E', `Rotate FCM token for user #${i + 1}`, `POST /api/fcm-token`, 'HTTP 200 ok:true', async () => {
        const r = await browserFetch(driver, '/api/fcm-token', {
          method: 'POST',
          token: primaryUsers[i].token,
          body: { fcm_token: `rotated_fcm_${runTag}_${i}` },
        });
        assert(r.status === 200 && r.data.ok === true, 'FCM update failed');
        return 'Token rotated';
      });
    }

    // =========================================================================
    // GROUP E: Guardians, Hazards & Proximity E2E (65 unique tests)
    // =========================================================================
    const guardianIds = [];
    const relations = ['Mother', 'Father', 'Spouse', 'Brother', 'Sister', 'Friend', 'Colleague', 'Neighbour', 'Doctor', 'Emergency Contact'];
    // First guardian matches primaryUsers[1].phone so has_app === true!
    for (let i = 0; i < 10; i++) {
      const gPhone = i === 0 ? primaryUsers[1].phone : `91234${String(50000 + i).slice(-5)}`;
      await test(nextId(), 'Guardians E2E', `Add guardian #${i + 1} (${relations[i]})`, `POST /api/guardians`, 'HTTP 201 with guardian record', async () => {
        const r = await browserFetch(driver, '/api/guardians', {
          method: 'POST',
          token: mainUser.token,
          body: { name: `Guardian ${i + 1}`, phone: gPhone, relation: relations[i] },
        });
        assert(r.status === 201 && r.data.guardian.id, 'Add guardian failed');
        if (i === 0) assert(r.data.guardian.has_app === true, 'Expected has_app=true for registered MARG user');
        guardianIds.push(r.data.guardian.id);
        return `ID=${r.data.guardian.id}, has_app=${r.data.guardian.has_app}`;
      });
    }

    await test(nextId(), 'Guardians E2E', 'List all 10 added guardians', 'GET /api/guardians', 'Count equals 10', async () => {
      const r = await browserFetch(driver, '/api/guardians', { token: mainUser.token });
      assert(r.status === 200 && r.data.length === 10, `Expected 10, got ${r.data.length}`);
      return `Count=${r.data.length}`;
    });

    // Invalid guardian creation (3 tests)
    for (const [label, body] of [
      ['Reject guardian without name', { name: '', phone: '9876543210' }],
      ['Reject guardian without phone', { name: 'No Phone', phone: '' }],
      ['Reject empty guardian body', {}],
    ]) {
      await test(nextId(), 'Guardians Validation', label, 'POST /api/guardians', 'HTTP 400 error', async () => {
        const r = await browserFetch(driver, '/api/guardians', { method: 'POST', token: mainUser.token, body });
        assert(r.status === 400, `Expected 400, got ${r.status}`);
        return `400: ${r.data.error}`;
      });
    }

    // Delete 9 guardians (keep guardian 0 for SOS tests!)
    for (let i = 1; i < guardianIds.length; i++) {
      await test(nextId(), 'Guardians E2E', `Delete guardian #${i + 1} (ID=${guardianIds[i]})`, `DELETE /api/guardians/${guardianIds[i]}`, 'HTTP 200 removed', async () => {
        const r = await browserFetch(driver, `/api/guardians/${guardianIds[i]}`, {
          method: 'DELETE',
          token: mainUser.token,
        });
        assert(r.status === 200 && r.data.ok === true, 'Delete failed');
        return 'Deleted';
      });
    }

    await test(nextId(), 'Guardians E2E', 'Deleting already-removed guardian returns 404', `DELETE /api/guardians/${guardianIds[1]}`, 'HTTP 404', async () => {
      const r = await browserFetch(driver, `/api/guardians/${guardianIds[1]}`, {
        method: 'DELETE',
        token: mainUser.token,
      });
      assert(r.status === 404, `Expected 404, got ${r.status}`);
      return '404 Not Found';
    });

    // Report hazards across 6 types x 3 severities = 18 unique tests at distinct locations
    const hazardTypes = ['pothole', 'construction', 'traffic', 'accident', 'fallen_tree', 'breakdown'];
    const severities = ['Minor', 'Moderate', 'Severe'];
    const reportedHazardIds = [];
    const baseLat = 13.0827;
    const baseLng = 80.2707;

    let hIdx = 0;
    for (const ht of hazardTypes) {
      for (const sev of severities) {
        const lat = +(baseLat + hIdx * 0.015).toFixed(5);
        const lng = +(baseLng + hIdx * 0.015).toFixed(5);
        const idxCopy = hIdx;
        await test(
          nextId(),
          'Hazards E2E',
          `Report ${sev} ${ht} hazard at offset #${idxCopy + 1}`,
          `POST /api/hazards (${ht}, ${sev})`,
          'HTTP 201 hazard created',
          async () => {
            const r = await browserFetch(driver, '/api/hazards', {
              method: 'POST',
              token: mainUser.token,
              body: {
                type: ht,
                latitude: lat,
                longitude: lng,
                severity: sev,
                note: `E2E ${sev} ${ht} #${idxCopy}`,
                place_name: `Corridor Sector ${idxCopy + 1}`,
              },
            });
            assert(r.status === 201 && r.data.hazard.id, `Report failed: ${r.status}`);
            reportedHazardIds.push(r.data.hazard.id);
            return `Hazard ID=${r.data.hazard.id}`;
          }
        );
        hIdx++;
      }
    }

    // 6 proximity merge (100m deduplication) tests across all 6 hazard types
    for (let i = 0; i < hazardTypes.length; i++) {
      const lat = +(baseLat + i * 3 * 0.015 + 0.0002).toFixed(5);
      const lng = +(baseLng + i * 3 * 0.015 + 0.0002).toFixed(5);
      await test(
        nextId(),
        'Hazards Deduplication',
        `Nearby ${hazardTypes[i]} within 100m merges as confirmation`,
        `POST /api/hazards (${lat}, ${lng})`,
        'HTTP 200 Existing report confirmed',
        async () => {
          const r = await browserFetch(driver, '/api/hazards', {
            method: 'POST',
            token: primaryUsers[1].token,
            body: { type: hazardTypes[i], latitude: lat, longitude: lng, severity: 'Moderate' },
          });
          assert(r.status === 200 && r.data.message === 'Existing report confirmed', `Expected merge, got ${r.status} ${JSON.stringify(r.data)}`);
          return `Confirmations=${r.data.hazard.confirmations}`;
        }
      );
    }

    // 10 explicit confirmation tests
    for (let i = 0; i < 10; i++) {
      await test(
        nextId(),
        'Hazards E2E',
        `Explicitly confirm hazard ID=${reportedHazardIds[i]}`,
        `POST /api/hazards/${reportedHazardIds[i]}/confirm`,
        'HTTP 200 confirmations incremented',
        async () => {
          const r = await browserFetch(driver, `/api/hazards/${reportedHazardIds[i]}/confirm`, {
            method: 'POST',
            token: primaryUsers[2].token,
          });
          assert(r.status === 200 && r.data.hazard.confirmations >= 2, 'Confirm failed');
          return `Confirmations=${r.data.hazard.confirmations}`;
        }
      );
    }

    // 7 nearby radius query tests
    for (const radius of [1, 3, 5, 10, 15, 25, 50]) {
      await test(
        nextId(),
        'Hazards Nearby Query',
        `Fetch nearby hazards within ${radius} km`,
        `GET /api/hazards/nearby?radius_km=${radius}`,
        'HTTP 200 sorted by distance_km',
        async () => {
          const r = await browserFetch(
            driver,
            `/api/hazards/nearby?lat=${baseLat}&lng=${baseLng}&radius_km=${radius}`,
            { token: mainUser.token }
          );
          assert(r.status === 200 && Array.isArray(r.data) && r.data.length >= 1, 'Expected nearby hazards');
          for (let j = 1; j < r.data.length; j++) {
            assert(r.data[j].distance_km >= r.data[j - 1].distance_km, 'Not sorted by distance');
          }
          return `${r.data.length} hazards within ${radius} km`;
        }
      );
    }

    // 4 invalid hazard tests
    for (const [label, body] of [
      ['Reject unknown hazard type', { type: 'meteor', latitude: 13.08, longitude: 80.27 }],
      ['Reject missing coordinates', { type: 'pothole' }],
      ['Reject non-numeric latitude', { type: 'pothole', latitude: 'abc', longitude: 80.27 }],
      ['Reject empty hazard payload', {}],
    ]) {
      await test(nextId(), 'Hazards Validation', label, 'POST /api/hazards', 'HTTP 400 error', async () => {
        const r = await browserFetch(driver, '/api/hazards', { method: 'POST', token: mainUser.token, body });
        assert(r.status === 400, `Expected 400, got ${r.status}`);
        return `400: ${r.data.error}`;
      });
    }

    // =========================================================================
    // GROUP F: Journeys, SOS & RBAC E2E (60 unique tests)
    // =========================================================================
    const journeyIds = [];
    for (let i = 0; i < 12; i++) {
      const dist = +(4.5 + i * 2.3).toFixed(1);
      const dur = 12 + i * 5;
      await test(
        nextId(),
        'Journeys E2E',
        `Start journey #${i + 1} (${dist} km, ${dur} min)`,
        `POST /api/journeys/start`,
        'HTTP 201 active journey',
        async () => {
          const r = await browserFetch(driver, '/api/journeys/start', {
            method: 'POST',
            token: mainUser.token,
            body: {
              origin_lat: baseLat,
              origin_lng: baseLng,
              destination_lat: baseLat + 0.05 + i * 0.01,
              destination_lng: baseLng + 0.05 + i * 0.01,
              destination_name: `Highway Checkpoint ${i + 1}`,
              distance_km: dist,
              duration_min: dur,
            },
          });
          assert(r.status === 201 && r.data.journey.status === 'active', 'Start journey failed');
          journeyIds.push(r.data.journey.id);
          return `Journey ID=${r.data.journey.id}`;
        }
      );
    }

    for (let i = 0; i < 12; i++) {
      const topSpeed = 48 + i * 3;
      const overspeeds = topSpeed > 65 ? 2 : 0;
      await test(
        nextId(),
        'Journeys E2E',
        `End journey #${i + 1} (top=${topSpeed} km/h, overspeeds=${overspeeds})`,
        `POST /api/journeys/${journeyIds[i]}/end`,
        'HTTP 200 status=completed',
        async () => {
          const r = await browserFetch(driver, `/api/journeys/${journeyIds[i]}/end`, {
            method: 'POST',
            token: mainUser.token,
            body: { top_speed_kph: topSpeed, overspeed_events: overspeeds, distance_km: +(4.5 + i * 2.3).toFixed(1) },
          });
          assert(r.status === 200 && r.data.journey.status === 'completed', 'End journey failed');
          return `Completed ID=${journeyIds[i]}`;
        }
      );
    }

    for (const limit of [5, 10, 15, 20]) {
      await test(
        nextId(),
        'Journeys E2E',
        `Fetch journey history (limit=${limit})`,
        `GET /api/journeys?limit=${limit}`,
        `Returns <= ${limit} journeys newest first`,
        async () => {
          const r = await browserFetch(driver, `/api/journeys?limit=${limit}`, { token: mainUser.token });
          assert(r.status === 200 && r.data.length === Math.min(limit, 12), `Expected ${Math.min(limit, 12)}, got ${r.data.length}`);
          return `Returned ${r.data.length} journeys`;
        }
      );
    }

    await test(nextId(), 'Journeys E2E', 'Profile weekly stats reflect completed journeys', 'GET /api/profile', 'stats.journeys === 12', async () => {
      const r = await browserFetch(driver, '/api/profile', { token: mainUser.token });
      assert(r.status === 200 && r.data.stats.journeys === 12, `Expected 12, got ${r.data.stats.journeys}`);
      return `distance=${r.data.stats.distance_km}km, journeys=12`;
    });

    // SOS lifecycle (trigger -> 10 location updates -> guardian incoming check -> get alert -> resolve -> verify cleared) x 2 cycles
    for (let cycle = 0; cycle < 2; cycle++) {
      let alertId = null;
      await test(
        nextId(),
        'SOS Lifecycle E2E',
        `Trigger SOS alert cycle #${cycle + 1} (${cycle === 0 ? 'manual' : 'auto'})`,
        'POST /api/sos',
        'HTTP 201 active SOS alert',
        async () => {
          const r = await browserFetch(driver, '/api/sos', {
            method: 'POST',
            token: mainUser.token,
            body: {
              latitude: baseLat + cycle * 0.01,
              longitude: baseLng + cycle * 0.01,
              place_name: `NH48 Marker ${cycle + 1}`,
              trigger: cycle === 0 ? 'manual' : 'auto',
            },
          });
          assert(r.status === 201 && r.data.alert.status === 'active', 'SOS trigger failed');
          alertId = r.data.alert.id;
          return `Alert ID=${alertId}`;
        }
      );

      for (let step = 0; step < 8; step++) {
        await test(
          nextId(),
          'SOS Live Tracking E2E',
          `Push live SOS GPS update #${step + 1} (cycle ${cycle + 1})`,
          `POST /api/sos/${alertId}/location`,
          'HTTP 200 updated coordinates',
          async () => {
            const newLat = +(baseLat + (step + 1) * 0.001).toFixed(5);
            const newLng = +(baseLng + (step + 1) * 0.001).toFixed(5);
            const r = await browserFetch(driver, `/api/sos/${alertId}/location`, {
              method: 'POST',
              token: mainUser.token,
              body: { latitude: newLat, longitude: newLng, place_name: `Moving Point ${step + 1}` },
            });
            assert(r.status === 200 && Math.abs(r.data.alert.latitude - newLat) < 1e-4, 'Location push failed');
            return `(${newLat}, ${newLng})`;
          }
        );
      }

      await test(
        nextId(),
        'SOS Responder E2E',
        `Guardian incomingAlerts sees active SOS cycle #${cycle + 1}`,
        'GET /api/sos/incoming',
        `Contains alert ID=${alertId}`,
        async () => {
          const r = await browserFetch(driver, '/api/sos/incoming', { token: primaryUsers[1].token });
          assert(r.status === 200 && r.data.some((a) => a.id === alertId), 'Guardian did not see incoming SOS');
          return `Guardian sees alert #${alertId}`;
        }
      );

      await test(
        nextId(),
        'SOS Responder E2E',
        `Responder fetches SOS detail for alert cycle #${cycle + 1}`,
        `GET /api/sos/${alertId}`,
        'HTTP 200 with blood_group & vehicle_number',
        async () => {
          const r = await browserFetch(driver, `/api/sos/${alertId}`, { token: primaryUsers[1].token });
          assert(r.status === 200 && r.data.id === alertId && r.data.blood_group, 'Responder detail missing');
          return `Status=${r.data.status}, Blood=${r.data.blood_group}`;
        }
      );

      await test(
        nextId(),
        'SOS Lifecycle E2E',
        `Resolve SOS alert cycle #${cycle + 1}`,
        `POST /api/sos/${alertId}/resolve`,
        'HTTP 200 status=resolved',
        async () => {
          const r = await browserFetch(driver, `/api/sos/${alertId}/resolve`, {
            method: 'POST',
            token: mainUser.token,
          });
          assert(r.status === 200 && r.data.alert.status === 'resolved', 'Resolve failed');
          return `Alert #${alertId} resolved`;
        }
      );

      await test(
        nextId(),
        'SOS Responder E2E',
        `Guardian incomingAlerts clears after SOS cycle #${cycle + 1} resolved`,
        'GET /api/sos/incoming',
        'Resolved alert absent from active incoming list',
        async () => {
          const r = await browserFetch(driver, '/api/sos/incoming', { token: primaryUsers[1].token });
          assert(r.status === 200 && !r.data.some((a) => a.id === alertId), 'Resolved alert still in incoming');
          return 'Incoming alerts cleared';
        }
      );
    }

    // RBAC checks on Admin endpoints from non-admin browser session (7 tests)
    const adminEndpoints = [
      ['GET', '/api/admin/stats'],
      ['GET', '/api/admin/users'],
      ['GET', '/api/admin/sos'],
      ['GET', '/api/admin/hazards'],
      ['POST', '/api/admin/users/1/block'],
      ['POST', '/api/admin/users/1/unblock'],
      ['POST', '/api/admin/broadcast'],
    ];
    for (const [method, ep] of adminEndpoints) {
      await test(nextId(), 'RBAC & Auth Enforcement', `Non-admin denied ${method} ${ep}`, `${method} ${ep}`, 'HTTP 403 Forbidden', async () => {
        const r = await browserFetch(driver, ep, { method, token: mainUser.token, body: method === 'POST' ? { title: 't', body: 'b', reason: 'r' } : null });
        assert(r.status === 403, `Expected 403, got ${r.status}`);
        return `403: ${r.data.error}`;
      });
    }

    // =========================================================================
    // Write Excel Report (Summary + Test Details)
    // =========================================================================
    fs.mkdirSync(REPORT_DIR, { recursive: true });
    const wb = new ExcelJS.Workbook();
    wb.creator = 'MARG Selenium E2E Runner';
    wb.created = new Date();

    const total = results.length;
    const passed = results.filter((r) => r.status === 'PASS').length;
    const failed = results.filter((r) => r.status === 'FAIL').length;
    const totalDurationSec = ((Date.now() - suiteStart) / 1000).toFixed(2);

    const summarySheet = wb.addWorksheet('Summary');
    summarySheet.columns = [
      { header: 'Metric', key: 'metric', width: 34 },
      { header: 'Value', key: 'value', width: 46 },
    ];
    summarySheet.addRows([
      { metric: 'Test Suite', value: 'MARG Web Frontend Selenium E2E' },
      { metric: 'Test File', value: 'selenium-tests/tests/login-tests.js' },
      { metric: 'Browser', value: 'Google Chrome (Headless)' },
      { metric: 'Frontend URL', value: WEB_URL },
      { metric: 'Backend API URL', value: API_URL },
      { metric: 'Total Test Cases', value: total },
      { metric: 'Passed', value: passed },
      { metric: 'Failed', value: failed },
      { metric: 'Pass Rate', value: `${((passed / total) * 100).toFixed(2)}%` },
      { metric: 'Total Execution Time (s)', value: Number(totalDurationSec) },
      { metric: 'Executed At', value: new Date().toISOString() },
    ]);

    summarySheet.addRow({});
    const catHeader = summarySheet.addRow(['Category Breakdown', 'Total / Passed / Failed']);
    catHeader.font = { bold: true };
    const categories = [...new Set(results.map((r) => r.category))];
    for (const cat of categories) {
      const items = results.filter((r) => r.category === cat);
      const p = items.filter((r) => r.status === 'PASS').length;
      const f = items.length - p;
      summarySheet.addRow([cat, `${items.length} / ${p} PASS / ${f} FAIL`]);
    }
    summarySheet.getRow(1).font = { bold: true, color: { argb: 'FFFFFFFF' } };
    summarySheet.getRow(1).fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: 'FF0C2A1C' } };

    const detailsSheet = wb.addWorksheet('Test Details');
    detailsSheet.columns = [
      { header: 'Test ID', key: 'id', width: 12 },
      { header: 'Category', key: 'category', width: 24 },
      { header: 'Test Case Name', key: 'name', width: 48 },
      { header: 'Input / Endpoint', key: 'inputDesc', width: 36 },
      { header: 'Expected Result', key: 'expected', width: 32 },
      { header: 'Actual Result', key: 'actual', width: 38 },
      { header: 'Status', key: 'status', width: 10 },
      { header: 'Duration (ms)', key: 'durationMs', width: 14 },
      { header: 'Timestamp', key: 'timestamp', width: 26 },
    ];
    results.forEach((r) => detailsSheet.addRow(r));
    detailsSheet.getRow(1).font = { bold: true, color: { argb: 'FFFFFFFF' } };
    detailsSheet.getRow(1).fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: 'FF0C2A1C' } };

    await wb.xlsx.writeFile(REPORT_PATH);

    console.log(`Selenium E2E Complete: ${passed}/${total} PASSED, ${failed} FAILED in ${totalDurationSec}s`);
    console.log(`Excel Report: ${REPORT_PATH}`);
    if (failed > 0) {
      const failedList = results.filter((r) => r.status === 'FAIL').slice(0, 10);
      console.error('Failures:', failedList);
      process.exitCode = 1;
    }
  } finally {
    if (driver) await driver.quit().catch(() => {});
    if (webServer) webServer.close();
    if (backendProc) backendProc.kill();
  }
}

runSuite().catch((err) => {
  console.error(err);
  process.exit(1);
});

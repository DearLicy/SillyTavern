// Real Flutter Web check for the editable Character Card V2 fields.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');

const themes = (process.env.SILLYTAVERN_QA_THEMES || 'light,dark').split(',');
const startupTimeout = Number(
  process.env.SILLYTAVERN_QA_STARTUP_TIMEOUT_MS || 30000,
);
const baseUrl =
  process.env.SILLYTAVERN_QA_BASE_URL ||
  'http://127.0.0.1:8089/SillyTavern/';

(async () => {
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM_EXECUTABLE,
    headless: true,
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  const report = [];
  try {
    for (const theme of themes) {
      const context = await browser.newContext({
        viewport: { width: 390, height: 844 },
        colorScheme: theme,
      });
      const fixture = JSON.parse(
        fs.readFileSync('.tmp/management-fixture.json', 'utf8'),
      );
      fixture.settings.ageConfirmed = true;
      fixture.settings.onboardingComplete = true;
      fixture.settings.themeMode = theme;
      const character = fixture.characters.find(
        (item) => item.id === 'char_gu',
      );
      assert.ok(character, 'character fixture must exist');
      character.creator = 'QA 作者';
      character.alternateGreetings = [
        '雨停了，要出去走走吗？',
        '早餐在桌上，先吃完再忙。',
      ];
      await context.addInitScript((data) => {
        localStorage.setItem(
          'flutter.sillytavern.v2.state',
          JSON.stringify(JSON.stringify(data)),
        );
      }, fixture);

      const page = await context.newPage();
      page.setDefaultTimeout(startupTimeout);
      const errors = [];
      page.on('pageerror', (error) => errors.push(error.message));
      page.on('console', (message) => {
        if (message.type() === 'error') errors.push(message.text());
      });

      try {
        await page.goto(`${baseUrl}#/character-editor/char_gu`, {
          waitUntil: 'domcontentloaded',
          timeout: startupTimeout,
        });
        await page
          .locator('flt-canvas-container canvas')
          .first()
          .waitFor({ state: 'visible', timeout: startupTimeout });
        await page
          .locator('flt-semantics-placeholder')
          .waitFor({ state: 'attached' });
        await page.evaluate(() =>
          document.querySelector('flt-semantics-placeholder')?.click(),
        );
        await page.getByText('编辑角色').first().waitFor();
        await page.mouse.move(195, 600);
        await page.mouse.wheel(0, 3700);
        await page.waitForTimeout(700);
        await page.screenshot({
          path: `.tmp/character-fields-${theme}.png`,
        });
        const semantics = await page.locator('body').ariaSnapshot();
        assert.match(semantics, /作者/);
        assert.match(semantics, /备选开场/);
        assert.match(semantics, /雨停了/);
        assert.deepEqual(errors, []);
        const result = {
          theme,
          creatorEditable: true,
          alternateGreetingsVisible: true,
          consoleErrors: errors,
        };
        report.push(result);
        console.log(JSON.stringify(result));
      } catch (error) {
        await page.screenshot({
          path: `.tmp/character-fields-failure-${theme}.png`,
        });
        throw error;
      } finally {
        await context.close();
      }
    }
    fs.writeFileSync(
      '.tmp/character-fields-report.json',
      JSON.stringify(report, null, 2),
    );
  } finally {
    await browser.close();
  }
})().catch((error) => {
  console.error(error.stack || error.message);
  process.exitCode = 1;
});

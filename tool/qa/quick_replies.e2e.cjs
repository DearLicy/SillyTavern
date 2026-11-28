// Fake provider only. Verifies Safe Quick Replies -> composer -> send.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');

(async () => {
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM_EXECUTABLE,
    headless: true,
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
    env: {
      ...process.env,
      TMPDIR: process.cwd() + '/.tmp',
      TMP: process.cwd() + '/.tmp',
      TEMP: process.cwd() + '/.tmp',
    },
  });
  const report = [];
  const themes = (process.env.SILLYTAVERN_QA_THEMES || 'light,dark').split(',');
  const startupTimeout = Number(
    process.env.SILLYTAVERN_QA_STARTUP_TIMEOUT_MS || 30000,
  );
  try {
    for (const theme of themes) {
      const context = await browser.newContext({
        viewport: { width: 390, height: 844 },
        colorScheme: theme,
      });
      const fixture = JSON.parse(
        fs.readFileSync('.tmp/management-fixture.json'),
      );
      fixture.messages = [];
      fixture.settings.ageConfirmed = true;
      fixture.settings.onboardingComplete = true;
      fixture.settings.themeMode = theme;
      fixture.settings.provider = {
        kind: 'openaiCompatible',
        baseUrl: 'https://quick-reply.example/v1',
        model: 'quick-reply-model',
        models: ['quick-reply-model'],
        rememberKey: true,
      };
      fixture.settings.quickReplies = {
        activeSetId: 'qrs-qa',
        sets: [
          {
            id: 'qrs-qa',
            name: 'QA 快速回复',
            items: [
              {
                id: 'qri-insert',
                label: '看窗外',
                message: '{{char}}看向{{user}}。',
                title: '插入并展开宏',
                enabled: true,
                order: 0,
              },
              {
                id: 'qri-replace',
                label: '安静下来',
                message: '/input （安静下来）',
                title: '替换草稿',
                enabled: true,
                order: 1,
              },
              {
                id: 'qri-unsupported',
                label: '未支持命令',
                message: '/trigger',
                title: '必须被拒绝',
                enabled: true,
                order: 2,
              },
            ],
          },
        ],
      };
      await context.addInitScript((data) => {
        if (localStorage.getItem('quick-replies-seeded')) return;
        localStorage.setItem('quick-replies-seeded', '1');
        localStorage.setItem(
          'flutter.sillytavern.v2.state',
          JSON.stringify(JSON.stringify(data)),
        );
        localStorage.setItem(
          'flutter.sillytavern.provider.apiKey.web',
          JSON.stringify('fake-quick-reply-key'),
        );
      }, fixture);

      const page = await context.newPage();
      page.setDefaultTimeout(30000);
      const errors = [];
      let requests = 0;
      let streamRequests = 0;
      page.on('pageerror', (error) => errors.push(error.stack || error.message));
      page.on('console', (message) => {
        if (message.type() === 'error') errors.push(message.text());
      });
      await page.route('https://quick-reply.example/**', async (route) => {
        try {
          const request = route.request();
          if (request.method() === 'OPTIONS') {
            return route.fulfill({
              status: 204,
              headers: {
                'access-control-allow-origin': '*',
                'access-control-allow-headers': '*',
              },
            });
          }
          assert.equal(
            new URL(request.url()).pathname,
            '/v1/chat/completions',
          );
          assert.equal(
            request.headers().authorization,
            'Bearer fake-quick-reply-key',
          );
          requests++;
          if (request.postDataJSON().stream === true) streamRequests++;
          const reply = `快速回复验收通过 ${streamRequests}。`;
          return route.fulfill({
            status: 200,
            contentType: 'text/event-stream',
            body:
              `data: ${JSON.stringify({ choices: [{ delta: { content: reply } }] })}\n\n` +
              'data: [DONE]\n\n',
          });
        } catch (error) {
          errors.push(error.message);
          return route.fulfill({ status: 500, body: 'mock contract failed' });
        }
      });

      const read = () =>
        page.evaluate(() =>
          JSON.parse(
            JSON.parse(localStorage.getItem('flutter.sillytavern.v2.state')),
          ),
        );
      const click = async (name) => {
        await page
          .getByRole('button', { name, exact: true, disabled: false })
          .last()
          .evaluate((element) => element.click());
        await page.waitForTimeout(350);
      };
      const clickQuickReply = async (label) => {
        await page
          .getByRole('button', { name: new RegExp(`^快捷回复 ${label}`) })
          .last()
          .evaluate((element) => element.click());
        await page.waitForTimeout(350);
      };
      const waitForUserMessage = (text) =>
        page.waitForFunction(
          (expected) => {
            const raw = localStorage.getItem('flutter.sillytavern.v2.state');
            if (!raw) return false;
            const data = JSON.parse(JSON.parse(raw));
            return data.messages.some(
              (message) => !message.fromAi && message.text === expected,
            );
          },
          text,
        );

      try {
        await page.goto(
          (process.env.SILLYTAVERN_QA_BASE_URL ||
            'http://127.0.0.1:8089/SillyTavern/') + '#/chat/thread_gu',
          { waitUntil: 'domcontentloaded', timeout: startupTimeout },
        );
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
        await page
          .getByRole('button', { name: /^快捷回复 看窗外/ })
          .waitFor();
        await page.screenshot({
          path: `.tmp/quick-replies-chat-${theme}.png`,
        });

        await clickQuickReply('看窗外');
        await click('发送');
        await waitForUserMessage('顾言看向林澈。');

        await clickQuickReply('安静下来');
        await click('发送');
        await waitForUserMessage('（安静下来）');

        await clickQuickReply('未支持命令');
        await page.getByText(/未支持的 Slash Command/).first().waitFor();
        await page.waitForTimeout(4500);

        await page.evaluate(() => {
          location.hash = '/quick-replies';
        });
        await page
          .getByRole('button', { name: /当前集合/ })
          .waitFor();
        await page.screenshot({
          path: `.tmp/quick-replies-manager-${theme}.png`,
        });
        const saved = await read();
        assert.equal(
          saved.messages.filter((message) => !message.fromAi).length,
          2,
        );
        assert.equal(streamRequests, 2);
        assert.deepEqual(errors, []);
        const result = {
          theme,
          insertMacroExpanded: true,
          replaceDraft: true,
          unsupportedCommandBlocked: true,
          managerVisible: true,
          requests,
          streamRequests,
          consoleErrors: errors,
        };
        report.push(result);
        console.log(JSON.stringify(result));
      } catch (error) {
        const evidence = {
          theme,
          error: error.message,
          requests,
          streamRequests,
          consoleErrors: errors,
          url: page.url(),
          semantics: await page.locator('body').ariaSnapshot(),
        };
        fs.writeFileSync(
          `.tmp/quick-replies-failure-${theme}-report.json`,
          JSON.stringify(evidence, null, 2),
        );
        await page.screenshot({
          path: `.tmp/quick-replies-failure-${theme}.png`,
        });
        throw error;
      } finally {
        await context.close();
      }
    }
  } finally {
    fs.writeFileSync(
      '.tmp/quick-replies-report.json',
      JSON.stringify(report, null, 2),
    );
    await browser.close();
  }
})().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});

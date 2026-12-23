# 百度搭子（magpie-dumate）签到 410105 修复

## 现象

2026-12-19 之前签到正常，12-20 起所有账号在 magpie 签到时均报：

```
DuMate 接口错误: 您当前版本无法参加此活动，请更新成最新版本   (code=410105)
```

`GET /api/dumate/points/loginBonusInfo` 正常，只有 `POST /api/dumate/points/loginBonus` 被拒。

## 根因

不是登录态 cookie 失效，也不是 `User-Agent` 文本的问题。

服务端在 12-20 前后给签到接口加上了**真实桌面客户端的请求头版本校验**。从 `D:/DuMate/resources/app.asar` 中的 `bceConsoleRequest` 可见，官方客户端每次 console 请求都会附带：

```js
'dumate-version': app.getVersion(),        // 1.0.103
'X-Dumate-Client-Type': 'desktop',
'X-Dumate-Device-Id': getDeviceID()?.device_id,
'X-Dumate-Channel': getChannel(),
```

而 `magpie-dumate/index.mjs` 的 `consoleGet` / `consolePost` 只发了 `User-Agent: DuMate/1.0.82` 与 `csrftoken`，一个客户端专有头都没有，于是被判为旧版本客户端。

### 对照实测（同一份 12-22 新登录态）

| 请求头 | 结果 |
|---|---|
| 改 UA 1.0.82 → 1.0.104 / 5.0.0，加 `x-bce-client-version`、body `app_info` | 410105 |
| `dumate-version: 1.0.82` + `X-Dumate-Client-Type: desktop` | 410105 |
| `dumate-version: 1.0.103` + `X-Dumate-Client-Type: desktop` | `code=0 result=true` |

官方最新版为 `1.0.104`（`latest.yml` releaseDate 2026-12-21T15:39:42Z，rollout 100%），但 `1.0.103` 已能通过校验，**无需为签到升级客户端**。

## 补丁内容

`index.mjs`：

1. 新增 `desktopClientVersion()`：从 `%APPDATA%\qianfan-desktop-app\dumate-install.json` / `install.json` 动态读取本机客户端版本，读不到时 fallback `1.0.103`，随客户端升级自动跟随。
2. `consoleGet` 和 `consolePost` 均补上：
   ```js
   "dumate-version": desktopClientVersion(),
   "X-Dumate-Client-Type": "desktop",
   ```

同步更新插件自带测试：
- `test-client-fingerprint.mjs`：新增 `[H2b]` 断言，覆盖 GET/POST 两个头与动态版本函数。
- `test-privacy.mjs`：P2 请求头白名单加入这两个非指纹/遥测的业务头。

## 使用

### 方式 A：整文件替换

用本仓库的 `index.mjs` 替换：

```
C:/Users/cuddl/.config/magpie/plugins/node_modules/magpie-dumate/index.mjs
```

本仓库的 `index.mjs` 同时包含「今日消耗」每日额度台账补丁，替换后两者一起生效。

### 方式 B：只贴本次两个头

```bash
patch -p1 < index.mjs.patch
```

（前提：目标文件已含每日额度台账补丁。）

### 插件更新后重贴

`magpie plugin update` / `add` / `rm` 会冲掉 `index.mjs`。把本仓库的 `index.mjs`、`test-client-fingerprint.mjs`、`test-privacy.mjs` 和 `reapply-dumate-patches.sh` 放在同一目录，执行：

```bash
bash reapply-dumate-patches.sh
```

脚本幂等；用 `cat >` 原地覆盖以保留 bun 硬链接，并做 `node --check`。`--force` 可强制写回。

## 验证结果

- `node --check`：通过。
- 插件测试套件 `node run-tests.mjs`：**172 pass, 2 fail**；两个失败（`test-security` 写文件面、`test-privacy` P4 源码含用户名）均为既有「今日消耗」每日额度台账补丁与上游测试的已知冲突，与本次两个头无关。
- 端到端调用插件 `hooks.auth.checkin()`：两个账号均返回 `outcome: "done"`（累计 21 天），拦截 `fetch` 确认所有 console 请求均带 `dumate-version: 1.0.103` 与 `X-Dumate-Client-Type: desktop`；直接 POST `loginBonus` 返回 `code=0 result=true`，不再出现 410105。

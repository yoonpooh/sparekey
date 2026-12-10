![Sparekey：让 AI 代理解锁你的 Mac，完成工作后再锁上](docs/assets/banner.png)

Sparekey 是一个 macOS CLI，让 AI 代理解锁你自己已登录的 Mac，在工作时遮住屏幕，并在任务结束后重新锁定。

[English](README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · 简体中文 · [Español](README.es.md)

## 工作方式

1. 代理运行 `sparekey unlock`。以你的用户身份运行的已签名 helper 会检查锁屏，输入保存在登录钥匙串中的密码，并遮住显示器。
2. 代理在遮罩下工作。代理的截图能看到桌面，而 Mac 前的人只看到遮罩。
3. 代理用解锁时得到的令牌运行 `sparekey lock`。如果你先回来，选择 **Take Control** 并用触控 ID 或密码确认。屏幕会回到你手中，代理也无法再重新锁定这台 Mac。

![代理工作时显示的 Sparekey 遮罩](docs/assets/cover.png)

## 要求

- macOS 13 或更高版本，并且你自己的账户已登录。Sparekey 不能在启动时解锁 FileVault、替任何人登录或解锁其他账户。
- 包含 Swift 5.9 或更高版本的 Xcode Command Line Tools。Homebrew 会从源码构建。
- 已解锁 Mac 上的本地终端。以普通用户运行 setup，不要使用 `sudo`。

## 安装

```sh
brew install yoonpooh/tap/sparekey
sparekey setup
sparekey doctor
```

setup 会为 helper 副本签名，把登录密码保存到登录钥匙串，启动用户级 LaunchAgent，并询问要安装哪些代理技能。要跳过询问，可加上 `--skill codex`、`--skill claude`、`--skill claude,codex` 或 `--no-skill`。
只在 setup 的隐藏提示中输入密码。如果 macOS 询问是否使用签名密钥，请选择 **允许**，不要选 **始终允许**。setup 提示时，在 系统设置 > 隐私与安全性 > 辅助功能 中打开 helper。

当 `sparekey doctor` 以 `All checks passed.` 结束时，代理就可以使用 Sparekey。请开始新的代理对话，以便它加载技能。

如需从源码构建，克隆本仓库后运行 `swift build -c release` 和 `.build/release/sparekey setup`。helper 安装在 `~/Library/Application Support/sparekey/bin/sparekey`，若要直接用名称运行 `sparekey`，请把它链接到 `PATH` 中的目录。

## 从 0.3.17 升级

```sh
brew upgrade sparekey
sparekey setup
sparekey doctor
sparekey --version
```

运行 setup 之前，后台 helper 仍是 0.3.17，因此命令会以 `helper_version_mismatch` 失败。setup 会用与之前相同的签名身份替换 helper；如果最初使用了 `--identity NAME`，请再次加上该选项。
只要 helper 仍能读取已保存的密码，setup 就不会再次询问。如果显示辅助功能未开启，请按 setup 的提示操作。
0.3.17 安装的技能会直接更新，不再询问。你修改过的技能会先确认，并保留 `SKILL.md.bak`。
当 doctor 以 `All checks passed.` 结束且版本显示 `sparekey 2.0.0` 时，升级即完成。之后请开始新的代理对话。

## 使用

已安装的技能会告诉代理何时解锁以及如何收尾。若要在锁定的 Mac 上手动运行：

```sh
sparekey probe --json
sparekey unlock --json
sparekey lock --lock-token "$TASK_LOCK_TOKEN" --json
```

`probe` 会唤醒显示器并检查登录输入框，不会读取或提交密码。`unlock` 成功后会返回 `lockToken`；请妥善保管，并在任务结束时传给 `lock`。如果 `probe` 已经返回带令牌的 `state: "unlocked"`，就跳过 `unlock`。
`TASK_LOCK_TOKEN` 只是该令牌的占位符，不是配置项。不要重新锁定一开始就已解锁的 Mac，不要用 `--force` 收尾；遇到 `relock_revoked` 时保持 Mac 现状。

[CLI 参考](docs/CLI.md) 列出了所有命令、选项、JSON 字段和退出码。Sparekey 用选项代替配置文件：`unlock --no-cover` 单次不显示遮罩，`setup --reset-password` 替换已保存的密码，`sparekey skill install --agent codex` 可稍后添加技能。

## 安全

安装前请阅读 [安全策略](SECURITY.md)。

- 任何以你的用户身份运行的进程都能请求 helper 解锁，因此只在可信的个人账户上使用。helper 只监听私有的本地套接字，不监听网络。
- helper 在读取密码前会检查控制台会话、Apple 签名的 `loginwindow`、账户名和安全密码输入框，每次尝试最多提交一次。30 秒限流和断路器会阻止重复尝试。
- 遮罩只遮住显示器，并不是锁；Mac 前的人仍可盲打输入。60 分钟的显示保持结束、Mac 被锁定或 helper 重启时，令牌也会失效。
- 不要把登录密码放进聊天、命令参数或环境变量，也不要在日志中留下锁定令牌。

## 故障排除

先运行 `sparekey doctor`。它检查安装和权限，不检查当前锁屏能否解锁。

| 代码 | 处理方法 |
| --- | --- |
| `not_set_up`, `helper_not_running`, `helper_version_mismatch` | 在本地终端运行 `sparekey setup`。 |
| `accessibility_missing` | 在 隐私与安全性 > 辅助功能 中打开 helper。若已打开，先移除再重新添加，然后重新运行 setup。 |
| `credential_unavailable` | 在本地重新运行 setup，按提示输入密码。 |
| `breaker_tripped`, `unlock_not_confirmed` | 停止尝试。如果密码已更改，在本地运行 `sparekey setup --reset-password`。 |
| `rate_limited` | 等待 30 秒，不要循环重试。 |
| `login_account_mismatch`, `login_window_unsupported`, `field_not_ready` | 停下来阅读错误信息。未经验证的输入框不会被输入任何内容。 |
| `relock_revoked` | 用户已接管。保持 Mac 现状。 |
| `display_sleep_not_confirmed` | Mac 可能已经锁定。先查看 `sparekey status` 再做其他操作。 |

代理可以尝试的有限对话框恢复见 [代理技能](skills/sparekey/SKILL.md)。probe 失败不会提交密码。

## 卸载

在本地终端运行 `sparekey uninstall`，然后运行 `brew uninstall sparekey`。卸载会删除 helper、已保存的密码、LaunchAgent、运行时文件以及 Sparekey 安装的技能，保留签名身份、辅助功能条目和你修改过的技能。

## 开发

```sh
scripts/check.sh
python3 scripts/render-assets.py
```

`scripts/check.sh` 运行 CI 的全部检查，不会接触已安装的 helper 或锁定状态。修改钥匙标志、遮罩或横幅后，请重新运行 `scripts/render-assets.py`，它会用与 helper 相同的代码重绘 `docs/assets` 中的图片。[shimmer 渲染器](scripts/render-shimmer/README.md) 在屏幕外采样遮罩动画。[签名实验](scripts/spike/README.md) 会改变本地钥匙串和 LaunchAgent 状态，请只在需要时运行。

发布历史见 [变更日志](CHANGELOG.md)。锁屏处理方式参考了 [Cindy](https://github.com/makecindy/cindy)，Sparekey 是独立实现。

## 许可证

[MIT](LICENSE)，copyright yoonpooh。

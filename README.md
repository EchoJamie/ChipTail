<p align="center">
  <img alt="" src="AppIcon.iconset/icon_128x128@2x.png" width="96" height="96">
</p>
<h1 align="center">ChipTail 栗动</h1>
<p align="center">看小动物的步伐，读懂 Mac 的 CPU 负载。点开菜单栏，查看系统状态，调节风扇转速。</p>
<p align="center">
  <a href="https://chiptail.echojamie.top/">官网</a> ·
  <a href="https://github.com/EchoJamie/ChipTail/releases">发布版本</a> ·
  <a href="#从源码构建">源码构建</a> ·
  <a href="CHANGELOG.md">更新记录</a> ·
  <a href="LICENSE">许可协议</a>
</p>

<p align="center">
  <img src="website/assets/monitor.png" width="44%" alt="监控面板中的 CPU 趋势、内存、磁盘、网络和双风扇调速">
  <img src="website/assets/settings.png" width="44%" alt="同一个弹出面板中的设置页">
</p>

## 安装与使用

支持 **macOS 14 及以上**，通用版包含 Apple 芯片和 Intel 两种架构。前面的截图使用示例数据。

从 [GitHub Releases](https://github.com/EchoJamie/ChipTail/releases) 下载 DMG，打开镜像，将 ChipTail 拖入「应用程序」。应用使用 Apple Development 签名，未公证。macOS 可能会限制打开下载的应用。

启动后在菜单栏找到栗鼠。应用常驻菜单栏，不显示 Dock 图标。

- **观察负载**　CPU 越空闲，小动物跑得越快。可选栗鼠、踏雪猫、长耳兔、燕子和仪表。启用系统「减少动态效果」后，动物显示静态姿势。
- **查看系统状态**　点开图标，查看最近两分钟的 CPU 趋势、各核心负载、温度、网速和运行时间。点内存或磁盘行展开明细。
- **调整偏好**　在面板右上角点齿轮或按 `⌘,`，可改图标、语言、外观和登录启动。在设置页点左上角箭头或按 `⌘[` 返回，按 `⌘W` 关闭面板。

### 风扇调速

1. 在面板底部查看当前模式和各风扇的实际转速。在支持的机型上，拖动滑块选择目标转速。多风扇共用一个目标值，范围取各风扇可调范围的交集。
2. 点「手动应用」，按 macOS 提示完成管理员授权。拖动滑块只改变待应用的数值。
3. 点「恢复自动」交回系统控制。手动调速期间正常退出应用也会尝试恢复自动模式。如果提示「恢复未确认」，请返回风扇控制查看原因和恢复状态。

温度和调速能力取决于机型和可用传感器。无风扇、读数不完整或无法确定共同范围时，面板会说明状态，手动调速不可用。

## 从源码构建

在 Mac 上安装带 Swift 6 工具链的 Xcode。运行单元测试无需签名证书，组装 App 和安装包需要钥匙串中可用的 Apple Development 签名身份。

```sh
git clone https://github.com/EchoJamie/ChipTail.git
cd ChipTail
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
make release-universal
open ChipTail.app
```

| 命令 | 产物 |
| --- | --- |
| `make release` | 当前架构的 `ChipTail.app` |
| `make release-universal` | 双架构的 `ChipTail.app` |
| `bash scripts/build-dmg.sh` 或 `make dmg` | `dist/ChipTail-<版本>-macOS-universal.dmg` |
| `make zip` | 同名 ZIP 压缩包 |
| `make package` | 一次构建和签名，同时生成 DMG 与 ZIP |

打包默认选择 `Apple Development`。若有多份证书，可将环境变量 `CODESIGN_IDENTITY` 设为目标身份的完整名称。同版本重打会替换同名产物，先卸载已打开的镜像。

## 官网与自动化

[官网源码](website/) 使用原生面板截图和应用动画帧，可交互模拟不同 CPU 负载。用 Node.js 24 构建，不需要安装前端依赖。构建后打开 `website/dist/index.html` 即可预览。

```sh
node website/build.mjs
```

| 工作流 | 触发和输出 |
| --- | --- |
| [macOS 测试](.github/workflows/tests.yml) | 应用相关的 PR 和 `main` 推送检查打包输入并运行 Swift 单元测试 |
| [官网构建](.github/workflows/website-build.yml) | 站点及共享资源变更或手动触发，检查静态站点构建。部署由 Vercel 负责 |
| [产品发布](.github/workflows/product-release.yml) | 仅推送 `v*` 标签时运行，调用同一个打包脚本，将 DMG 和附注标签正文发布到 GitHub Releases |

**官网部署**　在 [Vercel](https://vercel.com/docs/git/vercel-for-github) 导入 `EchoJamie/ChipTail`，生产分支为 `main`。保留仓库根目录作为 Root Directory，构建时需要读取根目录下的版本、图标和许可文件。[vercel.json](vercel.json) 已指定构建命令和输出目录。自定义域名在 Vercel 项目的 Domains 中管理。

**配置签名**　按 [GitHub 的证书导入说明](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications)，在仓库 Actions Secrets 中分别设置 `MACOS_CERTIFICATE_P12_BASE64` 和 `MACOS_CERTIFICATE_PASSWORD`。可用仓库变量 `MACOS_SIGNING_IDENTITY` 指定 Apple Development 身份。证书、私钥和密码不得写入代码库。

**准备版本**　以 [Info.plist](Info.plist) 的 `CFBundleShortVersionString` 为产品版本，独立维护构建号 `CFBundleVersion`。发布前核对 `main` 目标提交、测试结果、版本和[更新记录](CHANGELOG.md)，补上发布日期。为该提交创建 `vX.Y.Z` 附注标签，正文写入本次中文更新说明和签名、公证状态。推送该标签会触发正式发布。普通提交和本地打包不会升版或发布。

## 许可协议

项目采用 [MIT + NO CLAUDE License（MITNC-1.0）](LICENSE)，含额外排除条款。完整许可文本随应用和官网提供。

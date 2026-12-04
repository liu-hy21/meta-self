# MetaSelf 真机安装

应用标识：com.metaself.app；名称：MetaSelf；最低系统：iOS 17.4。

App 图标已接入 Assets.xcassets/AppIcon.appiconset，登录页同步使用 BrandLogo.imageset。根据用户对字节跳动 Logo 风格的参考，第二版使用内置 imagegen 生成，提示词核心为：原创 MetaSelf 图标、不同高度的五根圆角竖条形成节奏和抽象 M、深森林绿背景、薄荷绿与奶油白搭配少量琥珀色、缩小后清晰、无文字与边框。输出为 1024 × 1024 RGB PNG，由 iOS 裁切外轮廓。登录页已移除底部模块名称一行。

## 连接与签名

1. 用数据线连接 iPhone 13 Pro，解锁并信任此电脑。
2. Xcode Settings → Accounts 登录 Apple ID；在项目 MetaSelfApp 的 Signing & Capabilities 选择对应 Team，保持自动签名。
3. 按手机与 Xcode 提示开启开发者模式并重新启动手机。
4. 选中该 iPhone 构建运行；若系统要求信任开发者，在手机设置中按提示完成。

未签名的 Archive 可验证真机 Release 构建，但不能直接安装。可安装的开发包需要有效证书和包含设备的描述文件；签名完成后使用 Xcode 或 devicectl 安装。

## 真实服务

登录界面已改为固定用户名 hangyu，服务器地址由 Info.plist 的 MetaSelfServerURL 自动读取；用户只需输入密码。服务端将用户名关联到原有 owner 账号，因此沿用原有数据。密码仅以 bcrypt 哈希保存于数据库，不写入 App。当前地址仍为局域网开发服务，切换网络或电脑 IP 后需更新构建配置。

手机中的 127.0.0.1 指手机自身。连接同一 Wi-Fi 后，在登录页服务器地址填写电脑的局域网服务地址。当前电脑地址为 http://192.168.1.93:3000（地址随网络变化）；电脑服务必须保持运行。应用已配置局域网访问说明，首次访问时允许本地网络权限。外网使用需另行提供可访问的 HTTPS 服务地址。

## 当前打包记录

后续连接 iPhone 13 Pro 并登录免费 Personal Team、开启开发者模式后，Debug 真机签名构建通过，签名校验通过；已通过 devicectl 安装 com.metaself.app。签名产物保存为 builds/MetaSelf-iPhone-development.app。首次启动被 iOS 的开发者信任检查拦截，需要用户在“设置 → 通用 → VPN 与设备管理”中信任对应开发者后再次启动。尚未确认手机上的登录和真实数据读取。

2026-12-01 真机 arm64 Release Archive 构建通过，输出为项目根目录 builds/MetaSelf-iPhone-unsigned.xcarchive。AppIcon 已确认包含在编译产物的 CFBundleIcons 中，模拟器构建亦通过并安装。该 Archive 未签名，尚不能在手机安装。检查时没有检测到真实 iPhone，钥匙串没有有效代码签名身份；签名与安装需在设备连接及 Apple ID 配置完成后继续。局域网后端已启动并确认可访问。

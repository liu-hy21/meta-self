# 分组 UI 规范

本文的分组主题适用于桌面 Web。iPhone 已取消按分组切换主题，统一使用 `MetaSelfStyle`；具体规则见 `docs/product/MetaSelf iPhone UIUX 二期改造方案.md`。

## 分组与视觉

| 分组 | 背景 / 卡片 / 主色 | 卡片 |
| --- | --- | --- |
| 家庭 | `#F8EFDF` / `#FFF6E6` / `#4A3326`，珊瑚/薄荷/淡紫栏目色 | 20px圆角、2px边框、轻量下沿阴影 |
| 玩转 | `#EFE6D4` / `#FFF8EC` / `#1C1917`，金色强调 | 16px圆角、1px细边框、轻阴影 |
| 我的仓库 | `#F4EFE3` / `#FFFAF0` / `#18332E`，浅绿选中态、系统中文字体 | 16px圆角、1px细边框、轻阴影 |

模块标题统一16px/600；模块间距与卡片内边距24px；内卡12px圆角、16px内边距；内容内部间距12px。页面按业务保留不同布局，共享视觉规则。

## 入口与组件

- `src/lib/ui-section.ts`：显式路由归属。家庭 `/library/family/**`；玩转 `/finance/**`、`/play/**`、`/library/video/**`、`/english/**`；我的仓库 `/body/**`、`/mind/**`、`/work/**`、`/relation/**`。
- `SectionTheme`：壳层主题上下文与命名空间变量；不修改根节点主题。看板、仓库路由返回null，继续使用原样式。
- `SectionCard` / `sectionCard`：带24px内边距的外卡；`sectionSurface`：不含内边距的曲面，适合拼接资产网格和媒体工作区。
- `sectionInsetCard`、`sectionModuleTitle`、`sectionField`、`sectionButton`、`sectionPrimaryButton`：常规内卡、标题、字段和操作。
- `SectionStatus`：成功/异常/中性状态，圆点和文字一起展示。
- `SectionDropdown`：通用下拉；服务端表单使用name/defaultValue，客户端受控使用value/onChange。触发器支持id以关联label。
- `SectionDisclosure`：仅在短屏视频布局折叠上传区，展开后在片单卡片内滚动，列表保持至少120px可用高度。
- 下拉通过Portal显示，携带当前分组主题，支持方向键、Home/End、Escape及选择后焦点返回。面板随触发器滚动定位，滚出可见区或点击外部关闭。
- `FinanceDropdown` 保留财商原调用接口，使用共用下拉的dark外观；财商token保持原导出名称。

## 页面、辅助栏与交互

- 财商AI保留蓝白消息面板、Markdown与流式交互。财商金额和消费规则只作用于财商。
- 家庭复用现有q系列组件，主题中的适配规则统一卡片、标题和表单；不再增加另一套q样式。
- 身体vital与关系relation组件通过personal主题适配，保留指标、趋势、原文、分析和角色工作区结构。
- 心态/工作日志及厨房做法侧栏由EvidenceRail承接，在1280px以下通过顶栏按钮展开，关闭时保留Portal挂载点。
- 三组页面在768px以下使用可展开导航，避免固定左栏挤占内容。普通页面由主内容区滚动；视频维持播放器/片单两块区域，片单内部滚动。
- 同一信息只出现一次。删除装饰性英文、重复说明与无用编号；英语教学正文、单位、股票代码和必要业务缩写保留。
- hover/focus/selected使用颜色、边框和透明度，不能让内容位置跳动。减少动态设置关闭非必要动画。
- 控件必须有可访问名称。状态文字不得仅靠颜色，弹窗支持Escape与键盘焦点。
- 响应式抽屉通过 `useSectionDrawer` 管理焦点、Escape、Tab边界与背景inert；关闭后返回触发器。个人主题字体也适用于Portal选项面板。
- 修改通用表单工具时，必须回归看板与仓库；不要全局覆盖pixel-box、body或根颜色变量。

## 回归工具

`npx tsx src/lib/ui-section.test.ts` 检查路由分组。

浏览器验证使用 `scripts/verify-section-ui.mjs`、`scripts/verify-section-interactions.mjs`、`scripts/verify-section-accessibility.mjs`。需要测试环境提供Playwright与Microsoft Edge；若Playwright通过临时工具安装，可用 `SECTION_UI_PLAYWRIGHT` 指向其 `index.mjs`。`SECTION_UI_URL` 默认为 `http://localhost:3001`。

截图和结果写入git忽略的 `.superpowers/sdd/2026-11-16-section-ui-consistency/`，不提交包含个人数据的截图。交互验证仅打开表单并检查值，不提交业务数据；AI界面测试拦截本地请求，不实际调用模型。

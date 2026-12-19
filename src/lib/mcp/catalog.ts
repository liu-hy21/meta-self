import { speakingTools } from "@/lib/speaking/contracts";
// Self-describing Agent MCP Handbook & Tool Catalog (metaself://catalog)

export const METASELF_MCP_CATALOG = {
  version: "1.1",
  server: "metaself-mcp",
  policy: {
    no_delete: true,
    statement:
      "STRICT NO-DELETE POLICY: MetaSelf MCP intentionally exposes ZERO delete/remove tools. Agents may read, create, and partially update (PATCH) records, or mark soft statuses (such as cancel_event). Physical deletion is strictly restricted to manual user actions inside the iOS app.",
    update_semantics:
      "All update/upsert tools use partial PATCH semantics: omitted fields keep their existing values.",
  },
  recommended_agent_handshake: [
    "1. Read resource `metaself://catalog` (or call `metaself_catalog`) to discover all domain tools and safety rules.",
    "2. Call `metaself_profile_summary` (~5 KB) for a fast user context overview.",
    "3. Use domain-specific `list_*` / `get_*` / `search_*` tools instead of full-database export whenever possible.",
    "4. Before writing Chongqing city events, read `event://schema` and `event://quality-rules` and call `check_event_duplicate`.",
  ],
  resources: [
    { uri: "metaself://catalog", purpose: "Complete Agent MCP tool catalog, domain map, and NO-DELETE safety rules." },
    { uri: "metaself://docs", purpose: "Project AGENTS.md, README.md, and PITFALLS.md documentation." },
    { uri: "metaself://summary", purpose: "Compact (~5 KB) user profile summary across 家庭 / 玩转 / 个人." },
    { uri: "metaself://overview", purpose: "3-hub card hierarchy and live record counts." },
    { uri: "metaself://export/all", purpose: "Full structured export across all hubs." },
    { uri: "metaself://hub/family", purpose: "Full structured export for 家庭 hub." },
    { uri: "metaself://hub/play", purpose: "Full structured export for 玩转 hub." },
    { uri: "metaself://hub/personal", purpose: "Full structured export for 个人 hub." },
    { uri: "event://schema", purpose: "Chongqing Events required/optional fields and source schema." },
    { uri: "event://categories", purpose: "Canonical 9 Chongqing event categories." },
    { uri: "event://districts", purpose: "Canonical 9 Chongqing central districts." },
    { uri: "event://data-dictionary", purpose: "Field semantics, enums, and automatic lifecycle rules." },
    { uri: "event://quality-rules", purpose: "Event collection, verification, exclusion, and deduplication rules." },
    { uri: "ops://schema", purpose: "Ops telemetry event and alert schema." },
    { uri: "ops://taxonomy", purpose: "Ops telemetry event category taxonomy." },
  ],
  domains: [
    { domain: "speaking", title: "职场口语与 L1–L6 素材",
      read_tools: speakingTools.filter(t => t.name.startsWith("get_")).map(t => ({name:t.name,purpose:t.description})),
      write_tools: speakingTools.filter(t => !t.name.startsWith("get_")).map(t => ({name:t.name,purpose:t.description})),
    },
    {
      domain: "discovery",
      title: "全局发现与检索",
      read_tools: [
        { name: "metaself_catalog", purpose: "获取完整 MCP 接口手册、域地图与零删除规范。" },
        { name: "metaself_get_project_docs", purpose: "读取项目根目录 AGENTS.md、README.md、PITFALLS.md 文档内容。" },
        { name: "metaself_profile_summary", purpose: "快速握手画像（约 5 KB），了解用户全貌。" },
        { name: "metaself_overview", purpose: "查看 家庭/玩转/个人 各卡片实时记录数。" },
        { name: "metaself_search", purpose: "跨全库按关键词搜索记录。" },
        { name: "metaself_get_card", purpose: "读取单张卡片的完整结构化数据。" },
        { name: "metaself_get_hub", purpose: "读取 家庭/玩转/个人 单个分区全部数据。" },
        { name: "metaself_export_all", purpose: "导出全库结构化数据（慎用，优先用分域工具）。" },
      ],
      write_tools: [],
    },
    {
      domain: "city_events",
      title: "重庆城市活动日历（玩转 · 好吃加好玩 → 活动）",
      read_tools: [
        { name: "get_event", purpose: "按 event_id 获取单个活动详情与来源。" },
        { name: "list_events", purpose: "按任意时间段（不限30天）、分类、行政区、价格、标签、收藏状态查询活动。" },
        { name: "search_events", purpose: "按关键词检索活动名称、简介、场馆、主办方与标签。" },
        { name: "get_event_sources", purpose: "查询指定活动的所有可追溯信息来源。" },
        { name: "aggregate_events", purpose: "按日期/星期/月份/行政区/分类/价格区间/标签做统计聚合。" },
      ],
      write_tools: [
        { name: "check_event_duplicate", purpose: "写入前检查是否重复（自动区分同演出不同场次）。" },
        { name: "create_event", purpose: "新增单条活动及来源（自动去重）。" },
        { name: "batch_create_events", purpose: "批量录入活动，逐条独立返回成功/重复/不完整/校验失败结果。" },
        { name: "update_event", purpose: "按 event_id 局部更新活动字段或追加来源。" },
        { name: "cancel_event", purpose: "将活动标记为已取消（软状态，不物理删除）。" },
      ],
    },
    {
      domain: "work_daily_logs",
      title: "工作日报、复盘与技术栈（个人 · 工作）",
      read_tools: [
        { name: "list_work_daily_logs", purpose: "按日期区间读取工作日报（每天最多一条）。" },
        { name: "list_work_info_logs", purpose: "读取工作复盘日志（occasion/outcome/next_change）。" },
        { name: "list_tech_stack", purpose: "读取个人技术栈清单（PROFICIENT/LEARNING/DEPRECATED）。" },
      ],
      write_tools: [
        { name: "upsert_work_daily_log", purpose: "新增或更新指定日期（默认当天）的工作日报，不可删除。" },
        { name: "add_work_info_log", purpose: "新增一条工作复盘日志。" },
        { name: "upsert_tech_stack_item", purpose: "按名称新增或更新技术栈条目状态与备注。" },
      ],
    },
    {
      domain: "saved_places",
      title: "好吃加好玩（玩转 · 好吃的店 & 好玩的地方）",
      read_tools: [
        { name: "list_saved_places", purpose: "按类型（dining/outing/all）、距离（NEARBY/AWAY）和关键词查询收藏地点。" },
      ],
      write_tools: [
        { name: "upsert_saved_place", purpose: "新增或局部更新「好吃的店」或「好玩的地方」。" },
      ],
    },
    {
      domain: "kitchen_and_chores",
      title: "厨房、购物清单、家务与客服（家庭）",
      read_tools: [
        { name: "list_kitchen_entries", purpose: "读取菜谱、调料、蔬菜、肉类、厨房清洁。" },
        { name: "list_shopping_items", purpose: "读取家庭补货/购物清单（可选含已购）。" },
        { name: "list_chores", purpose: "按频率（DAILY/WEEKLY/MONTHLY）与未完成状态读取家务。" },
        { name: "list_support_contacts", purpose: "读取家庭设备客服联系方式。" },
      ],
      write_tools: [
        { name: "upsert_kitchen_entry", purpose: "新增或更新菜谱、食材调料或清洁项。" },
        { name: "add_shopping_item", purpose: "向家庭补货清单添加物品（自动按名称去重）。" },
        { name: "complete_shopping_item", purpose: "标记购物清单项为已购或撤销。" },
        { name: "add_chore_log", purpose: "新增家务待办记录。" },
        { name: "complete_chore", purpose: "标记家务已完成或撤销完成。" },
        { name: "upsert_support_contact", purpose: "新增或更新设备客服联系方式。" },
      ],
    },
    {
      domain: "quotes_and_ideas",
      title: "名言与想法资产",
      read_tools: [
        { name: "list_quotes", purpose: "按分类（WANG_CHUAN/OTHER/OWN/JUDGMENT）和关键词读取名言。" },
        { name: "list_ideas", purpose: "读取想法资产的文字与元数据（不含大图二进制）。" },
      ],
      write_tools: [
        { name: "add_quote", purpose: "新增一条名言或个人判断。" },
      ],
    },
    {
      domain: "body_and_mind",
      title: "身体与心态（个人）",
      read_tools: [
        { name: "get_body_profile", purpose: "读取完整身体档案：基本信息、饮食习惯、睡眠习惯、近期睡眠记录、看病记录、体检/报销元数据与信息日志。" },
        { name: "list_body_logs", purpose: "按日期读取身体围度/体重测量日志与身体信息记录。" },
        { name: "list_mind_logs", purpose: "读取心态文字记录与每日情绪评分日志。" },
      ],
      write_tools: [
        { name: "add_body_measure_log", purpose: "记录体重、体脂率、胸围/腰围/腿围等测量数据。" },
        { name: "add_sleep_log", purpose: "记录睡眠（入睡/起床 HH:mm），直接显示在 iOS 身体 → 睡眠 Tab。" },
        { name: "add_body_info_log", purpose: "新增一条身体自由文本日志（body/diet/sleep/exam）。" },
        { name: "add_medical_visit", purpose: "记录一条看病/医院就诊记录。" },
        { name: "update_body_profile", purpose: "局部更新身高、生日、性别、血型等基本信息。" },
        { name: "update_body_diet", purpose: "局部更新蛋白质/脂肪/碳水/维生素饮食习惯。" },
        { name: "update_body_sleep_habit", purpose: "局部更新日常睡眠习惯摘要。" },
        { name: "add_mind_log", purpose: "新增一条情绪或心理状态记录。" },
      ],
    },
    {
      domain: "finance",
      title: "财商与账本（玩转 · 仅消费支持 MCP 写入，其余只读）",
      read_tools: [
        { name: "get_finance_overview", purpose: "读取财商档案、当前持仓与账本概览。" },
        { name: "list_finance_ledger", purpose: "按日期、收支类型（INCOME/EXPENSE/TRANSFER）与分类筛选账本流水。" },
      ],
      write_tools: [
        { name: "add_finance_expense", purpose: "仅新增一笔消费（EXPENSE）账本流水（需指定分类与金额）。收入/转账/持仓/计划/档案严格只读。" },
      ],
    },
    {
      domain: "wardrobe",
      title: "衣橱（玩转）",
      read_tools: [
        { name: "list_wardrobe_items", purpose: "按分类与关键词读取衣橱单品元数据与属性（不含大图二进制）。" },
      ],
      write_tools: [
        { name: "metaself_add_wardrobe_item", purpose: "通过 base64 图片与属性直接录入新衣物。" },
        { name: "update_wardrobe_item", purpose: "局部更新已有衣物的名称、分类或属性（不修改图片）。" },
      ],
    },
    {
      domain: "household_assets_and_gifts",
      title: "家庭资产与礼物（家庭）",
      read_tools: [
        { name: "list_household_assets", purpose: "读取家庭物品人民币估值清单及总估值。" },
        { name: "list_gifts", purpose: "按对象（ELDERS/PARTNER）读取送礼灵感清单。" },
      ],
      write_tools: [
        { name: "upsert_household_asset", purpose: "新增或更新家庭资产名称与人民币估值（元）。" },
        { name: "add_gift", purpose: "新增一条送长辈或送恋人的礼物灵感。" },
      ],
    },
    {
      domain: "relation_bc",
      title: "BC · 亲密关系（个人）",
      read_tools: [
        { name: "list_relation_people", purpose: "读取人物列表及互动/档案计数。" },
        { name: "get_relation_person", purpose: "读取指定人物资料、近期互动与分析报告摘要。" },
      ],
      write_tools: [
        { name: "add_relation_interaction", purpose: "为指定人物追加一条新互动记录（不修改历史聊天）。" },
        { name: "upsert_relation_person", purpose: "新增 BC 角色或局部更新指定人物的档案字段（按 person_id 或姓名匹配，不删除）。" },
      ],
    },
    {
      domain: "file_and_digital_assets",
      title: "工作文件库（只读）与数字资产（查询和新增）",
      read_tools: [
        { name: "list_work_assets", purpose: "只读工作文件库文件名、大小、SHA-256 与上传时间。" },
        { name: "list_digital_assets", purpose: "查询数字资产元数据。" },
        { name: "upload_digital_asset", purpose: "新增数字资产，提供文件名与 UTF-8 文本或 Base64，限 10 MiB，可用 operation_id 防重复。" },
      ],
      write_tools: [],
    },
    {
      domain: "home_twin",
      title: "我的住宅数字孪生（家庭）",
      read_tools: [
        { name: "get_home_twin", purpose: "读取住宅档案、房间、住宅资产、设计经验与完善清单。" },
      ],
      write_tools: [
        { name: "upsert_home_asset", purpose: "新增或局部更新住宅内家具/家电/设施/材料档案。" },
        { name: "add_home_design_experience", purpose: "沉淀一条结构化装修设计经验。" },
      ],
    },
    {
      domain: "today_pulse",
      title: "「今天」非线性智能推荐脉冲（Push 最高优先级）",
      read_tools: [
        { name: "list_today_pulses", purpose: "读取当前生效的推荐卡及历史用户反馈（useful/dismissed），用于校准触发阈值。" },
      ],
      write_tools: [
        { name: "push_today_pulse", purpose: "当 Agent 跨模块分析出高价值结论时，向「今天」首页推送 1 张克制的推荐卡（自动按标题去重，过期自动退场）。" },
      ],
    },
    {
      domain: "showcase",
      title: "全流程 · 展示面（管理 + 问题）",
      read_tools: [
        { name: "get_showcase_overview", purpose: "读取 85/15 配比健康度、三平台包装、内容流、文案/BGM 与展示面问题列表。" },
      ],
      write_tools: [
        { name: "upsert_showcase_post", purpose: "新增或更新展示面内容草稿/记录。" },
        { name: "upsert_showcase_issue", purpose: "新增或更新展示面问题（待解决/已解决，不删除）。" },
        { name: "upsert_showcase_profile", purpose: "更新微信/小红书/抖音三平台账号包装（昵称/简介/调性备注）。" },
      ],
    },
    {
      domain: "dots",
      title: "Dots 常驻个人 AI 代理（对标 ChatGPT Dots · 零删除）",
      read_tools: [
        { name: "get_dot_workspace", purpose: "读取 Dot 身份形象、近期主线程消息、后台动态、审批队列、记忆与技能。" },
        { name: "list_dot_memories", purpose: "读取 Dot 跨对话私密记忆笔记（偏好、进行中事项、事实）。" },
        { name: "list_dot_skills", purpose: "读取可复用技能列表与执行周期。" },
        { name: "list_dot_approvals", purpose: "读取待审批与已决定的审批请求（检查用户是否批准或拒绝）。" },
        { name: "list_dot_activities", purpose: "读取后台动态时间线记录。" },
      ],
      write_tools: [
        { name: "post_dot_message", purpose: "向用户常驻 Dot 主线程发送主动消息或汇报卡片。" },
        { name: "log_dot_activity", purpose: "记录或更新 Dot 后台任务时间线状态。" },
        { name: "request_dot_approval", purpose: "暂停外部 Agent 敏感操作，向 iOS Dots 发送「批准 / 拒绝」交互卡片。" },
        { name: "upsert_dot_memory", purpose: "新增、更新、置顶或归档 Dot 私密记忆（不物理删除）。" },
        { name: "upsert_dot_skill", purpose: "新增或更新可复用 Dot 技能（不物理删除）。" },
      ],
    },
    {
      domain: "ops",
      title: "运营中心与全链路埋点（Agent-First · 零删除）",
      read_tools: [
        { name: "ops_get_overview", purpose: "获取健康分（0-100）、扣分根因拆解、环比 Delta% 与活跃告警。" },
        { name: "ops_query_events", purpose: "多条件检索 iOS/API/MCP/LLM/Dots/Sync 脱敏事件流。" },
        { name: "ops_aggregate_events", purpose: "自由多维聚合（按来源/事件名/模块/状态码/小时/天等 group_by）。" },
        { name: "ops_get_timeseries", purpose: "获取小时或天级事件量、错误率与平均延迟趋势序列。" },
        { name: "ops_get_api_metrics", purpose: "按路由查看 API 调用量、错误率、P50/P90/P95/P99 延迟与慢请求样本。" },
        { name: "ops_get_mcp_metrics", purpose: "按工具查看 MCP 调用量、成功率、P50/P95 延迟与最近失败。" },
        { name: "ops_get_llm_and_dots_metrics", purpose: "查看模型调用量、Token 消耗、延迟与 Dots 技能/审批率。" },
        { name: "ops_get_usage_analytics", purpose: "查看模块冷热排行、Tab 分布、会话时长、24h 热力与沉睡模块。" },
        { name: "ops_get_data_inventory", purpose: "盘点全库各业务表实时记录总量与近 7 天增量。" },
        { name: "ops_list_alerts_and_notes", purpose: "读取运维告警与历史 Agent 巡检简报。" },
      ],
      write_tools: [
        { name: "ops_track_event", purpose: "外部 Agent 主动上报自定义脱敏运维/采集事件。" },
        { name: "ops_run_diagnostics", purpose: "运行 24h 自动 SRE 巡检诊断并可选生成告警。" },
        { name: "ops_upsert_alert", purpose: "按 code 去重创建告警，或更新为 acknowledged/resolved。" },
        { name: "ops_add_note", purpose: "向运营中心写入巡检简报或优化建议（iOS 设置内可见）。" },
      ],
    },
  ],
} as const;

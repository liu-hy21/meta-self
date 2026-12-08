# 关系照片墙本机优先实施计划

1. 为 `RelationPersonRecord` 增加稳定的本机照片墙占位记录，为 `RelationPhotoWorkspace` 增加草稿人物 ID 重映射能力。
2. 让 XX/YY 导航直接进入本机照片墙，并把“解析远端人物 + 上传草稿 + 刷新快照”移入照片墙工作区。
3. 按照片墙名称隔离 AppCache 作用域；本地优先加载，在线只做增量同步，不覆盖本机草稿。
4. 增加 Core 纯逻辑检查，验证占位 ID、草稿重映射和 JSON 持久化。
5. 运行检查、Swift 编译、`git diff --check`，再构建并安装到已连接的 iPhone 13 Pro 验证。

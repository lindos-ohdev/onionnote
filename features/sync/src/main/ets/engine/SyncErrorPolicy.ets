/**
 * 同步致命错误判定：配置/认证级别错误应立即中止整轮同步，
 * 文件级 400 属单项失败不中止。
 */
export function isFatalSyncError(message: string): boolean {
  // 400 只可能出现在文件级请求（PROPFIND 已成功才会走到执行阶段），
  // 属单项失败而非配置/认证错误，不应中止整轮同步。
  return message.includes('(401)') || message.includes('(403)') ||
    message.includes('服务器地址') ||
    message.includes('认证失败') || message.includes('无权限') ||
    // 连接被代理/VPN/网络中断（describeNetworkError 统一前缀）：后续文件请求只会
    // 全部同样失败，立即中止并展示单条明确原因，避免刷出 N 条重复失败项。
    message.includes('网络错误');
}

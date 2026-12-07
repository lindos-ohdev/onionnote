/** 外部链接安全校验结果。 */
export class ExternalLinkValidation {
  allowed: boolean = false;
  normalizedUrl: string = '';
  scheme: string = '';
  reason: string = '';
}

/**
 * 出站外部链接白名单校验器（防恶意 Markdown 触发危险本地/应用协议）。
 * 仅允许 http://、https://、mailto:。
 */
export class ExternalLinkGuard {
  private static readonly MAX_URL_LENGTH: number = 2048;

  public static validate(raw: string): ExternalLinkValidation {
    const res: ExternalLinkValidation = new ExternalLinkValidation();
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      res.reason = 'empty';
      return res;
    }
    if (trimmed.length > ExternalLinkGuard.MAX_URL_LENGTH) {
      res.reason = 'too_long';
      return res;
    }
    // 禁止包含控制字符（含 CR/LF/NUL/Tab），防止参数或头注入。
    if (/[\u0000-\u001F\u007F]/.test(trimmed)) {
      res.reason = 'control_char';
      return res;
    }
    const lower: string = trimmed.toLowerCase();
    if (lower.startsWith('https://') || lower.startsWith('http://')) {
      const scheme: string = lower.startsWith('https://') ? 'https' : 'http';
      const prefixLen: number = scheme.length + 3;
      const afterScheme: string = trimmed.substring(prefixLen);
      const slashIdx: number = afterScheme.indexOf('/');
      const queryIdx: number = afterScheme.indexOf('?');
      const hashIdx: number = afterScheme.indexOf('#');
      let endAuthority: number = afterScheme.length;
      if (slashIdx >= 0 && slashIdx < endAuthority) {
        endAuthority = slashIdx;
      }
      if (queryIdx >= 0 && queryIdx < endAuthority) {
        endAuthority = queryIdx;
      }
      if (hashIdx >= 0 && hashIdx < endAuthority) {
        endAuthority = hashIdx;
      }
      const authority: string = afterScheme.substring(0, endAuthority);
      if (authority.length === 0 || /\s/.test(authority)) {
        res.reason = 'invalid_host';
        return res;
      }
      res.allowed = true;
      res.scheme = scheme;
      res.normalizedUrl = `${scheme}://${afterScheme}`;
      return res;
    }
    if (lower.startsWith('mailto:')) {
      const rest: string = trimmed.substring(7).trim();
      if (rest.length === 0 || rest.indexOf('@') <= 0 || /\s/.test(rest)) {
        res.reason = 'invalid_mailto';
        return res;
      }
      res.allowed = true;
      res.scheme = 'mailto';
      res.normalizedUrl = `mailto:${rest}`;
      return res;
    }
    res.reason = 'disallowed_scheme';
    return res;
  }
}

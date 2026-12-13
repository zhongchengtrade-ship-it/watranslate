# WATranslate · WhatsApp 气泡实时翻译

iOS 17.3.1 · RootHide rootless · arm64e · 注入式 dylib（无需越狱 deb 注入框架）

---

## 一、手机上拿到 dylib（GitHub Actions 编译，全程手机可操作）

因为没有 clang，编译放在 GitHub 上做。你只需要一个 GitHub 账号。

### 1. 建仓库

Safari 打开 https://github.com/new

- Repository name：`watranslate`
- 选 **Private**（无所谓，Public 也行）
- 勾 **Add a README file**
- Create repository

### 2. 上传四个文件

仓库页 → **Add file** → **Upload files**，把本目录下这些拖进去：

```
WATranslate.xm
Makefile
.github/workflows/build.yml        ← 注意路径必须带 .github/workflows/
```

GitHub 网页上传支持拖文件夹，把整个 `.github` 文件夹拖到根目录即可。

> 从手机上上传：Safari 里点「选择文件」能从「文件」App 选。先把这四个文件用 Filza 从本目录拷贝到「文件」App 的 iCloud Drive 或「我的 iPhone」，再从网页选。

### 3. 触发编译

上传后 **Actions** 标签 → 左侧 `build-dylib` → 右侧 **Run workflow** → **Run workflow**。

首次跑约 3–5 分钟（要 clone theos）。绿勾后：

- 点进这次 run
- 页面底部 **Artifacts** → `WATranslate-dylib` → 下载
- Safari 下载得到一个 zip，用 Filza 解压出 `WATranslate.dylib`

失败就看 `build-log` artifact，把里面的报错贴给我。

### 4. 拷到本地目录

Filza 把 `WATranslate.dylib` 放到：

```
/var/mobile/wadylib/WATranslate.dylib
```

（自己 `mkdir /var/mobile/wadylib`）

---

## 二、解密 WhatsApp（App Store 版必须做）

App Store 装的 WhatsApp 二进制是 FairPlay 加密的，直接注入无效。

用截图里的 **Patcher**（arm64e 图标）：

1. 打开 Patcher → 选 WhatsApp
2. 选 **Decrypt / 解密**
3. 输出目录选 `/var/mobile/decrypted/`
4. 等它跑完，得到 `WhatsApp.app`（已解密）

> 如果你本来就有解密好的 WhatsApp IPA，跳过这步。

---

## 三、注入

用截图里的 **白魔注入器**：

1. 打开 → 选择目标：解密后的 `WhatsApp.app`（或 IPA）
2. 选择 dylib：`/var/mobile/wadylib/WATranslate.dylib`
3. 注入方式选 **主二进制 Load Command 注入**（不是 weak / 不是 framework 模式）
4. 执行，得到注入后的 IPA

---

## 四、安装

用截图里的 **TrollStore Lite**：

1. 打开 TrollStore Lite
2. 选注入后的 IPA → **Install**
3. 装之前先卸载原 App Store 版 WhatsApp（否则签名冲突）

---

## 五、隐藏越狱

用截图里的 **Relaxin**：

1. 打开 Relaxin
2. 把 WhatsApp 加入隐藏列表
3. 开启隐藏

RootHide 本身已有隐藏能力，但 WhatsApp 对 `/var/jb` 的探测比较激进，双重保险。

---

## 六、验证

打开 WhatsApp，随便进一个聊天。

- 气泡下方出现灰字「翻译中…」，1 秒内变青色译文 → 成功
- 点译文可切回原文（灰色斜体观感）

看日志：

```bash
# NewTerm
log stream --predicate 'eventMessage CONTAINS "[WATranslate]"' --style compact
```

应该看到：

```
[WATranslate] loaded v1.0.0 · lang=zh-CN · pid=1234
```

---

## 七、排错表

| 症状 | 原因 | 处理 |
|---|---|---|
| 完全没有译文，也没日志 | dylib 没被加载 | 检查注入方式是否选「主二进制」；`otool -L WhatsApp` 看有没有 `@executable_path/WATranslate.dylib` |
| 有 `loaded` 日志但无译文 | hook 没命中 cell | 见下方「调整 hook 点」 |
| WhatsApp 一开就闪退 | 越狱检测 / 签名不对 | Relaxin 隐藏；dylib 用 ldid -S 重签 |
| 「翻译中…」不消失 | 网络被拦 | 关掉代理/DNS 过滤；或把 `kTargetLang` 改成 `en` 测试 |
| 译文重复叠几层 | cell 复用去重失效 | 把 `tr_key` 判断改成 `[host viewWithTag:TR_TAG]` 唯一化 |
| 只有部分消息翻译 | 部分气泡用了不同 cell 类 | 见下方 |

### 调整 hook 点（hook 没命中时）

在手机上 dump 类名：

```bash
export PATH=/var/jb/usr/bin:/var/jb/bin:$PATH

# 装 frida 后
frida -U -n WhatsApp -q -e 'ObjC.classes.filter(c=>/Cell|MessageView/.test(c)).map(c=>c.toString()).join("\n")' 2>/dev/null | head -60

# 或纯 strings
APP=$(ls -d /private/var/containers/Bundle/Application/*/WhatsApp.app 2>/dev/null | head -1)
strings "$APP/WhatsApp" | grep -E "^WA.*(Cell|MessageView)$" | sort -u | head -40
```

拿到名字后，在 `WATranslate.xm` 里把

```objc
%hook UICollectionViewCell
```

换成

```objc
%hook WATextMessageCell        // ← 换成 dump 出的真的类名
```

---

## 八、可调参数

`WATranslate.xm` 顶部：

```objc
static NSString *const kTargetLang = @"zh-CN";
```

常用值：`zh-TW` `en` `ja` `ko` `es` `pt` `ru` `ar` `th` `vi`

改完 push 到 GitHub，Actions 自动重跑，重新下载 artifact 覆盖即可。

---

## 九、换翻译后端（避免 Google 限流）

把 `TRTranslate()` 里那段 URLSession 换成你自己的 Worker：

```objc
NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:
    [NSURL URLWithString:@"https://YOUR-WORKER.workers.dev/tr"]];
req.HTTPMethod = @"POST";
[req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
req.HTTPBody = [NSJSONSerialization dataWithJSONObject:
    @{@"text": text, @"to": kTargetLang} options:0 error:nil];
```

Cloudflare Worker 端：

```js
export default {
  async fetch(req) {
    const { text, to } = await req.json();
    const u = `https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=${to}&dt=t&q=${encodeURIComponent(text)}`;
    const r = await fetch(u);
    const j = await r.json();
    return Response.json({ t: j[0].map(s => s[0]).join('') });
  }
}
```

---

## 十、文件清单

```
watranslate/
├── WATranslate.xm              dylib 源码（唯一需要改的文件）
├── Makefile                    Theos library.mk 构建
├── .github/workflows/build.yml GitHub Actions
└── README.md                   本文件
```

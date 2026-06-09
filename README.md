# OFD Quick Look Plugin

macOS Quick Look 插件，支持直接在 Finder 中预览 OFD 格式的中国电子发票。

## 功能

- ✅ Finder 空格键快速预览 OFD 文件
- ✅ 生成缩略图显示
- ✅ 支持多页 OFD 文档
- ✅ 渲染文字内容（包括中文字体映射）
- ✅ 渲染内嵌图片（印章、二维码等）
- ✅ 自动字体回退（SimSun → STSongti-SC 等）

## 系统要求

- macOS 12.0+
- Xcode Command Line Tools (for Swift 5.9+)

## 安装

### 用户级安装（推荐）

```bash
make install
```

### 系统级安装

```bash
make install-system
```

### 手动安装

```bash
make bundle
cp -R OFDQuickLook.qlgenerator ~/Library/QuickLook/
qlmanage -r
```

## 验证

```bash
# 查看插件是否被加载
qlmanage -m plugins | grep -i ofd

# 测试预览
qlmanage -p /path/to/your-file.ofd

# 测试缩略图
qlmanage -t /path/to/your-file.ofd
```

安装后可能需要重启 Finder：

```bash
killall Finder && open /System/Library/CoreServices/Finder.app
```

## 开发

```bash
# 构建
make build

# 打包 bundle
make bundle

# 清理
make clean
```

## 工作原理

1. **解析 OFD 容器**：OFD 文件本质是一个 ZIP 包，包含 XML 结构和资源文件
2. **提取 XML**：解析 `OFD.xml`、`Document.xml`、页面 `Content.xml`
3. **字体映射**：将 OFD 中的字体（宋体、黑体等）映射到 macOS 系统字体
4. **渲染**：使用 CoreGraphics + CoreText 将页面渲染为 PNG 图像
5. **预览**：通过 Quick Look API 返回预览图像

## OFD 格式说明

OFD (Open Fixed-layout Document) 是中国国家标准（GB/T 33190-2016）规定的版式文档格式，广泛用于电子发票、电子证照等领域。

## 限制

- 目前不支持矢量图形（路径）的完整渲染
- 复杂的图文混排可能有偏差
- 不支持加密的 OFD 文件
- 渲染性能取决于文档复杂度

## License

MIT

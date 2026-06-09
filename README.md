# OFD Preview for macOS

macOS 上预览 OFD 格式（中国电子发票标准）的工具集。

## 项目组成

### 1. `ofd2png` - CLI 转换工具

将 OFD 文件转换为 PNG 图片：

```bash
# 构建
make build

# 使用
swift run ofd2png input.ofd [output.png]

# 或安装后使用
make cli        # 安装到 /usr/local/bin
ofd2png invoice.ofd invoice.png
```

### 2. `OFDQuickLook` - 核心解析/渲染库

Swift 动态库，提供 OFD 文件的完整解析和渲染能力：

- ZIP 容器解析
- OFD XML 结构解析（OFD.xml / Document.xml / Content.xml）
- 中文字体自动映射（SimSun → STSongti-SC 等）
- 多页文档渲染
- 内嵌图片支持（印章、二维码等）

### 3. Quick Look 插件（遗留，macOS 12-13）

构建传统 `.qlgenerator` 格式：

```bash
make bundle      # 构建插件
make install-user # 安装 (macOS 12-13)
```

> ⚠️ **注意**：Apple 自 macOS 12 起已弃用 `.qlgenerator` API。
> 在 macOS 14+ 上，推荐使用 `.appex` Preview Extension 方式。
> macOS 26.5+ 已内置 OFD 支持（`public.ofd` UTI + ImageKit OFD 预览扩展）。

## 系统要求

- macOS 12.0+
- Xcode 15.0+（Swift 5.9+）

## 开发说明

```
Sources/
├── OFDQuickLook/        # 核心库
│   ├── OFDModels.swift   # 数据模型
│   ├── OFDParser.swift   # OFD/ZIP 解析器
│   ├── OFDRenderer.swift # CoreGraphics 渲染器
│   └── EntryPoint.swift  # Quick Look C 入口 (legacy)
└── ofd2png/              # CLI 工具
    └── main.swift
```

## 关于 macOS 原生 OFD 支持

macOS 26.5 (Sequoia) 已内置 OFD 预览支持：

- **UTI**: `public.ofd`（"Open Fixed-layout Document"，CoreTypes 系统类型）
- **预览扩展**: `/System/Library/Frameworks/Quartz.framework/.../OFD_Preview.appex`
- **缩略图扩展**: `/System/Library/Frameworks/Quartz.framework/.../OFD_Thumbnail.appex`

如果系统原生支持满足需求，则无需安装本插件。
本项目的核心价值在于提供可自定义的 OFD 解析/渲染引擎。

## License

GPL-3.0

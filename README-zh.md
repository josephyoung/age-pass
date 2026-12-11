# age-pass

用 [age](https://github.com/FiloSottile/age) 加密的密码管理器，兼容 [pass](https://www.passwordstore.org/) 的部分命令。专为 Termux on Android 打造，无需 GPG agent。

为什么不用原版 `pass`？GPG 依赖 `gpg-agent`，需要 Unix socket 和进程 fork，在 Android 的进程隔离和 Termux 的 `proot` 环境下经常出问题。`age` 无 agent、无守护进程，只有文件级密钥对。

[English](README.md)

## 安装

```bash
git clone https://github.com/josephyoung/age-pass.git
cd age-pass
./install.sh                        # 默认: ~/bin, ~/.age
./install.sh /usr/local/bin         # 自定义 bin 目录
./install.sh ~/bin /mnt/custom-age  # 自定义 age 存储目录
```

依赖 `age` 和 `tree`，未安装时 `install.sh` 会自动通过 `pkg` 安装（Termux）。

## 用法

```
pass [show|insert|list|ls|rm|remove|delete|upgrade-key|version|--version|help] [name]
```

```bash
pass insert github/token    # 静默输入密码
pass show github/token      # 解密输出
pass list                   # 树形列出所有条目
pass rm github/token        # 删除
pass rm work/api-keys/      # 删除嵌套分类
pass delete github/token    # 同上
pass version                # 查看 age-pass 版本
pass --version              # 等同于 pass version
pass help                   # 帮助
```

`rm`、`remove` 和 `delete` 接受密码库内的相对路径，支持任意深度。密码条目和空分类直接删除。分类有内容时，输入 `y` 或 `Y` 才会删除分类及其全部内容。直接回车或输入 `n`、`N` 会取消。同一条路径既有密码条目又有分类时，优先选择密码条目。要明确选择分类，在路径末尾加 `/`。

## 将现有密码库升级为抗量子加密

使用 age 和 age-keygen 1.3 或更高版本运行 `pass upgrade-key`。确认提示会显示目标密码库和条目数。输入 `y` 或 `Y` 后生成 ML-KEM-768 + X25519 混合密钥，并重新加密所有条目。直接回车或输入 `n` 会取消。

命令会在切换密钥前逐一验证条目。迁移中断后，下次访问密码库的 `pass` 命令会先恢复再继续。升级期间请暂停其他工具对同一密码库的写入。较旧的 age 无法读取升级后的条目，升级前已存在的密文副本仍使用原加密方式。

## 从 GPG pass 迁移

安装、预览迁移和校验步骤见[面向 Agent 的安装与迁移指南（英文）](docs/agent-guide.md)。

## 自定义存储目录

```bash
PASS_AGE_DIR=/custom/path pass list
```

或安装时通过 `install.sh` 第二个参数指定默认值。

## 结构

```
~/.age/
├── keys.txt          # age 密钥对 (chmod 600)
└── secrets/          # 加密后的密码文件 (.age)
    ├── email/
    │   └── gmail.age
    └── github/
        └── token.age
```

## 测试

```bash
./pass-test.sh
```

## License

MIT

## 更新日志

已发布版本见 [Git 标签](https://github.com/josephyoung/age-pass/tags)，各版本的改动见 [CHANGELOG.md](CHANGELOG.md)。

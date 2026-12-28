#!/bin/bash

# ==========================================================
# diy-part1.sh   Feeds注入 + 插件克隆 + 默认主题收口（修订版）
# 思路：
#   第一步 把仓库固定文件(FEEDS_CONF)里的源去重追加进【克隆下来的源码】
#           去重升级为【整行去重 + 按源名(src-git 名称)去重】双重判断
#   第二步 克隆指定第三方插件到源码 package/custom_packages
#   第三步 若启用了多主题，注释各主题抢默认的 mediaurlbase，
#           并生成统一收口的 zz-set-default-theme 脚本
# ==========================================================

# ---- 路径变量 ----
# 仓库里你固定的那个 feeds 源清单（FEEDS_CONF 在 .yml 里定义）
SRC="${GITHUB_WORKSPACE}/${FEEDS_CONF}"
# clone 下来的源码目录（优先用 SOURCE_DIR 变量，没定义则退回 openwrt）
OPENWRT_DIR="${GITHUB_WORKSPACE}/${SOURCE_DIR:-openwrt}"
# 写入目标：源码自带的 feeds 默认配置
DST="${OPENWRT_DIR}/feeds.conf.default"

echo ">>> 仓库 feeds 清单 : $SRC"
echo ">>> 目标(源码)文件 : $DST"

if [ -z "$FEEDS_CONF" ]; then
    echo "错误：.yml 里没有定义 FEEDS_CONF 变量"
    exit 1
fi
if [ ! -f "$SRC" ]; then
    echo "错误：仓库 feeds 文件不存在: $SRC"
    exit 1
fi
if [ ! -f "$DST" ]; then
    echo "错误：源码 feeds.conf.default 不存在: $DST"
    exit 1
fi

# ==========================================================
# 第一步：把仓库 feeds 注入到【克隆下来的源码】(不污染仓库)
#   去重逻辑：整行完全相同 -> 跳过；整行不同但源名重复 -> 告警并跳过
#   (防止同一 feed 名出现两条不同 URL，导致 make 时互相覆盖或报错)
# ==========================================================
echo ">>> 注入前 feeds.conf.default <<<"
cat "$DST"; echo ""

while IFS= read -r line || [ -n "$line" ]; do
    [ -z "$line" ] && continue
    [[ "$line" =~ ^# ]] && continue

    # 提取源名：feeds.conf 行格式为 src-git/src-link/src-svn/src-git-full <name> <url>;<branch>
    feed_name=$(echo "$line" | awk '{print $2}')

    # 判断 1：整行完全相同 -> 已存在，跳过
    if grep -qF "$line" "$DST"; then
        echo "  >> [跳过] 已存在(整行相同): $line"
        continue
    fi

    # 判断 2：源名已存在但 URL 不同 -> 冲突，告警并跳过(保留源码自带的那条)
    if [ -n "$feed_name" ] && grep -Eq "^[[:space:]]*src-[a-zA-Z-]+[[:space:]]+${feed_name}[[:space:]]" "$DST"; then
        echo "  >> [跳过] 源名重复(同名不同源,保留自带): ${feed_name}"
        continue
    fi

    echo "$line" >> "$DST"
    echo "  >> [注入] $line"
done < "$SRC"

echo ">>> 注入后 feeds.conf.default <<<"
cat "$DST"; echo ""

# 同步到真正生效的 feeds.conf
cp "$DST" "${OPENWRT_DIR}/feeds.conf"
echo ">>> feeds.conf 已同步 <<<"

# ==========================================================
# 第二步：克隆指定插件到源码 package/custom_packages
# ==========================================================
cd "$OPENWRT_DIR" || { echo "错误：无法进入源码目录: $OPENWRT_DIR"; exit 1; }
rm -rf package/custom_packages
mkdir -p package/custom_packages

clone_pkg() {
    local repo="$1" branch="$2" dir="$3"
    if [ -d "$dir" ]; then
        echo "  >> [跳过] 目录已存在: $dir"
    else
        echo "  >> [克隆] $repo (分支:$branch)"
        git clone --depth 1 -b "$branch" "$repo" "$dir" \
            || echo "  >> [警告] 克隆失败: $repo (分支 $branch 是否存在?)"
    fi
}

# ---------------- 主题美化类 (启用哪个就取消对应行注释) ----------------
# clone_pkg "https://github.com/itsma1Ge/luci-theme-7dollar.git"      "main"   "package/custom_packages/luci-theme-7dollar"
# clone_pkg "https://github.com/jerrykuku/luci-theme-argon.git"       "master" "package/custom_packages/luci-theme-argon"
# clone_pkg "https://github.com/mrjoechen/luci-theme-carbon.git"      "main"   "package/custom_packages/luci-theme-carbon"
# clone_pkg "https://github.com/sirpdboy/luci-theme-kucat.git"        "main"   "package/custom_packages/luci-theme-kucat"
# clone_pkg "https://github.com/sirpdboy/luci-app-kucat-config.git"   "main"   "package/custom_packages/luci-app-kucat-config"
# clone_pkg "https://github.com/eamonxg/luci-theme-aurora.git"        "main"   "package/custom_packages/luci-theme-aurora"
# clone_pkg "https://github.com/derisamedia/luci-theme-arwi.git"      "master" "package/custom_packages/luci-theme-arwi"
# clone_pkg "https://github.com/derisamedia/luci-theme-alpha.git"     "master" "package/custom_packages/luci-theme-alpha"
# clone_pkg "https://github.com/animegasan/luci-app-alpha-config.git" "main"   "package/custom_packages/luci-app-alpha-config"
# clone_pkg "https://github.com/AngelaCooljx/luci-theme-material3.git" "main"  "package/custom_packages/luci-theme-material3"
# clone_pkg "https://github.com/anothaDev/luci-theme-vantage.git"     "master" "package/custom_packages/luci-theme-vantage"

# ---------------- 网络测速类 ----------------
clone_pkg "https://github.com/sirpdboy/netspeedtest.git"        "main"   "package/custom_packages/netspeedtest"

# ---------------- 高级网络工具类 ----------------
clone_pkg "https://github.com/sbwml/luci-app-mosdns"            "v5"     "package/custom_packages/mosdns"
clone_pkg "https://github.com/pymumu/luci-app-smartdns.git"     "master" "package/custom_packages/luci-app-smartdns"
clone_pkg "https://github.com/timsaya/openwrt-bandix.git"       "main"   "package/custom_packages/openwrt-bandix"
clone_pkg "https://github.com/timsaya/luci-app-bandix.git"      "main"   "package/custom_packages/luci-app-bandix"
clone_pkg "https://github.com/timsaya/openwrt-bandix-plus.git"  "main"   "package/custom_packages/openwrt-bandix-plus"
clone_pkg "https://github.com/timsaya/luci-app-bandix-plus.git" "main"   "package/custom_packages/luci-app-bandix-plus"

# ==========================================================
# 第三步：默认主题收口 (防多主题抢界面)
#   仅在克隆了 >=1 个主题时才需要；全部主题被注释时可跳过整段。
#   做法：把所有主题里的 mediaurlbase 设置行注释掉(谁都不许抢默认)，
#         再用 zz- 前缀脚本统一决定默认主题(在所有 uci-defaults 中最后执行)。
#   使用：取消下面函数的调用注释，并把 zz-set-default-theme 里要用的主题行取消注释。
# ==========================================================
set_default_theme() {
    local path="package/custom_packages/"
    local target="luci.main.mediaurlbase="

    echo ">>> 全量扫描并注释各主题抢默认(mediaurlbase)的设置..."
    find "$path" -type f \( -name "Makefile" -o -path "*/etc/uci-defaults/*" \) | while read -r file; do
        if grep -q "$target" "$file"; then
            echo "  命中并注释: $file"
            sed -i "/$target/s/^\([[:blank:]]*\)\([^#[:blank:]]\)/\1# \2/" "$file"
        fi
    done
    echo ">>> 抢默认注释处理完成。"

    # 生成统一收口的默认主题脚本 (zz- 前缀保证最后执行)
    mkdir -p files/etc/uci-defaults
    cat << "EOF" > files/etc/uci-defaults/zz-set-default-theme
#!/bin/sh

# 统一设置默认主题 (取消对应主题的两行注释即可生效，只留一组)

# 默认主题为 Argon
# uci set luci.themes.Argon=/luci-static/argon
# uci set luci.main.mediaurlbase=/luci-static/argon
# uci commit luci

# 默认主题为 Vantage
# uci set luci.themes.Vantage=/luci-static/vantage
# uci set luci.main.mediaurlbase=/luci-static/vantage
# uci commit luci

exit 0
EOF
    chmod +x files/etc/uci-defaults/zz-set-default-theme
    echo ">>> 默认主题收口脚本已生成: files/etc/uci-defaults/zz-set-default-theme"
}

# 启用主题后取消下一行注释以执行收口逻辑：
# set_default_theme

echo "diy-part1.sh 全部执行完毕！本地编译环境已就绪。"

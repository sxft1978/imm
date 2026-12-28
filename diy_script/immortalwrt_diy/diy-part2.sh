#!/bin/bash
# ============================================================
# diy-part2.sh — OpenWrt 构建流程增强脚本（最终版）
# 功能：
#   1. 极速拉取并注入 golang / rust 包。
#   2. 清理冲突包 open-app-filter
#   3. 注入 banIP 世界地图数据
#   4. 配置 SSH 双端口（Dropbear 2222 / OpenSSH 22）
# ============================================================

set -euo pipefail

# ---------- 路径配置 ----------
# 补丁源目录：GitHub Actions 环境使用工作区，本地编译回退到上级目录
if [ "$GITHUB_ACTIONS" = "true" ] && [ -n "$GITHUB_RUN_ID" ]; then
    PATCHES_SRC_DIR="$GITHUB_WORKSPACE"
else
    PATCHES_SRC_DIR="../imm"
fi
# 清理可能存在的临时残留
rm -rf temp_repo

inject_feed() {
    local repo_url="$1" feed_dir="$2"; shift 2
    local paths=("$@")

    [ "${#paths[@]}" -eq 0 ] && { echo "❌ 未指定注入路径"; return 1; }
    echo "⚡ 正在从 $repo_url 拉取至 $feed_dir ..."

    git clone --filter=blob:none --sparse --depth=1 "$repo_url" temp_repo
    pushd temp_repo > /dev/null
    git sparse-checkout set "${paths[@]}"
    local fallback_time=$(git log -1 --format=%cd --date=unix)
    popd > /dev/null

    for p in "${paths[@]}"; do
        if [ -d "temp_repo/$p" ]; then
            local pkg_name=$(basename "$p")
            local dest_path="$feed_dir/$pkg_name"

            mkdir -p "$(dirname "$dest_path")"

            # 清理软链接
            local feed_name=$(echo "$feed_dir" | cut -d'/' -f2)
            local link_path="package/feeds/${feed_name}/${pkg_name}"
            [ -L "$link_path" ] && rm -f "$link_path"

            # 备份并替换
            if [ -d "$dest_path" ]; then
                mv "$dest_path" "${dest_path}.CLOD"
            fi
            cp -r "temp_repo/$p" "$dest_path"

            # 更新时间戳
            local file_time=$(cd temp_repo && git log -1 --format=%cd --date=unix -- "$p" 2>/dev/null)
            [ -z "$file_time" ] && file_time="$fallback_time"
            find "$dest_path" -exec touch -m -d "@$file_time" {} +

            echo "✅ 已注入: $pkg_name"
        fi
    done

    rm -rf temp_repo
}


# ---------- 注入 banIP 世界地图数据 ----------
# 将 world-50m.json 拷贝到 banIP LuCI 前端静态资源目录
inject_banip() {
    local banip_ui_dir="./feeds/luci/applications/luci-app-banip/htdocs/luci-static/resources/view/banip/"
    local source_file="$PATCHES_SRC_DIR/diy_script/custom_packages/banip/world-50m.json"

    echo "🌍 注入 banIP 世界地图数据..."

    if [ -f "$source_file" ]; then
        mkdir -p "$banip_ui_dir"
        cp -a "$source_file" "$banip_ui_dir"
        echo "  ✅ banIP 世界地图数据注入完成"
    else
        echo "  ⚠️ world-50m.json 不存在，跳过 banIP 数据注入"
    fi
}

# ---------- 配置 SSH 双端口 ----------
# 生成 uci-defaults 脚本：Dropbear 监听 2222，OpenSSH 监听 22
configure_ssh() {
    local uci_dir="files/etc/uci-defaults"

    echo "🔐 配置 SSH 双端口..."

    mkdir -p "$uci_dir"

    cat << 'EOF' > "$uci_dir/99-custom-ssh-config"
#!/bin/sh

# --- 1. 停止 OpenSSH 服务（避免端口冲突） ---
/etc/init.d/sshd stop 2>/dev/null

# --- 2. 配置 Dropbear 监听 2222 端口 ---
uci set dropbear.@dropbear[0].Port='2222'
uci commit dropbear

# --- 3. 配置 OpenSSH 监听 22 端口并允许 root 登录 ---
SSHD_CONFIG="/etc/ssh/sshd_config"
if [ -f "$SSHD_CONFIG" ]; then
    sed -i 's/^#*PermitRootLogin.*/PermitRootLogin yes/' "$SSHD_CONFIG"
    sed -i 's/^#*Port.*/Port 22/' "$SSHD_CONFIG"
fi

# --- 4. 按顺序启动 OpenSSH 服务 ---
/etc/init.d/sshd enable
/etc/init.d/sshd start

exit 0
EOF

    chmod +x "$uci_dir/99-custom-ssh-config"
    
    echo "  ✅ SSH 双端口配置完成"
}

# ============================================================
# 主流程
# ============================================================

# 1. 注入 golang / rust 包
# inject_feed "https://github.com/coolsnowwolf/packages.git" "feeds/packages/lang" "lang/rust"
# inject_feed "https://github.com/openwrt/packages.git" "feeds/packages/lang" "lang/golang"
#./scripts/feeds install -a
    

# ssrp需要的依赖包
inject_feed "https://github.com/coolsnowwolf/packages.git" "feeds/packages/net" \
    "net/3proxy"
./scripts/feeds install -a

# 2. 清理冲突包 open-app-filter
echo "🧹 清理冲突包 open-app-filter ..."
rm -rf ./feeds/packages/net/open-app-filter
echo "  ✅ 冲突包已清理"

# 3. 注入 banIP 世界地图数据
inject_banip

# 4. 配置 SSH 双端口
configure_ssh

# 5.ssrp需要的依赖包
inject_feed "https://github.com/coolsnowwolf/packages.git" "feeds/packages/net" \
    "net/3proxy"

chmod +x $PATCHES_SRC_DIR/openwrt/files/etc/uci-defaults/99-custom-settings

echo "✅ 全部构建增强配置完成"

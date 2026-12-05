#!/bin/bash

red='\033[0;31m'
green='\033[0;32m'
yellow='\033[0;33m'
cyan='\033[0;36m'
plain='\033[0m'

V1_SERVICE="Aiko-Server-v1"
V1_BIN_DIR="/usr/local/Aiko-Server-v1"
V1_BIN_PATH="${V1_BIN_DIR}/Aiko-Server"
V1_CONFIG_DIR="/etc/Aiko-Server-v1"
V1_CONFIG_FILE="${V1_CONFIG_DIR}/aiko.yml"
V1_CERT_DIR="${V1_CONFIG_DIR}/cert"
V1_SERVICE_FILE="/etc/systemd/system/${V1_SERVICE}.service"
V1_CLI_PATH="/usr/bin/aiko-server-v1"

SCRIPT_SOURCE="${BASH_SOURCE[0]:-$0}"
SCRIPT_DIR=""
if [[ -f "$SCRIPT_SOURCE" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_SOURCE")" && pwd)"
fi
DEFAULT_REPO_RAW_BASE="https://raw.githubusercontent.com/dtai52hz/AikoPanel-V1-V3-Merged/main"

[[ $EUID -ne 0 ]] && echo -e "${red}Lỗi:${plain} Script này phải chạy với quyền root! (Hãy chạy: sudo -i)" && exit 1

detect_os_arch() {
    if [[ -f /etc/redhat-release ]]; then
        release="centos"
    elif grep -Eqi "debian" /etc/issue /proc/version 2>/dev/null; then
        release="debian"
    elif grep -Eqi "ubuntu" /etc/issue /proc/version 2>/dev/null; then
        release="ubuntu"
    elif grep -Eqi "centos|red hat|redhat|rocky|alma|oracle linux" /etc/issue /proc/version 2>/dev/null; then
        release="centos"
    else
        echo -e "${red}Không nhận diện được hệ điều hành. Chỉ hỗ trợ Debian / Ubuntu / CentOS / Rocky / Alma.${plain}"
        exit 1
    fi

    local raw_arch
    raw_arch=$(uname -m)
    case "$raw_arch" in
        x86_64|x64|amd64) arch="64" ;;
        aarch64|arm64) arch="arm64-v8a" ;;
        s390x) arch="s390x" ;;
        *)
            echo -e "${red}Không hỗ trợ kiến trúc CPU: ${raw_arch}.${plain}"
            exit 1
            ;;
    esac
}

install_deps() {
    echo -e "${cyan}[*] Đang cài đặt các gói phụ thuộc...${plain}"
    if [[ "$release" == "centos" ]]; then
        if command -v dnf >/dev/null 2>&1; then
            dnf install -y epel-release >/dev/null 2>&1 || true
            dnf install -y wget curl unzip tar crontabs socat openssl
        else
            yum install -y epel-release >/dev/null 2>&1 || true
            yum install -y wget curl unzip tar crontabs socat openssl
        fi
    else
        apt-get update -y
        apt-get install -y wget curl unzip tar cron socat openssl
    fi
}

normalize_host_with_scheme() {
    local host="$1"
    host="${host%/}"
    if [[ ! "$host" =~ ^https?:// ]]; then
        host="https://${host}"
    fi
    echo "$host"
}

map_node_type() {
    local raw="$1"
    local lowered
    lowered=$(echo "$raw" | tr '[:upper:]' '[:lower:]')
    case "$lowered" in
        0|vless)
            MAPPED_NODE_TYPE="V2ray"
            MAPPED_ENABLE_VLESS="true"
            ;;
        1|vmess|v2ray)
            MAPPED_NODE_TYPE="V2ray"
            MAPPED_ENABLE_VLESS="false"
            ;;
        2|trojan)
            MAPPED_NODE_TYPE="Trojan"
            MAPPED_ENABLE_VLESS="false"
            ;;
        3|ss|shadowsocks)
            MAPPED_NODE_TYPE="Shadowsocks"
            MAPPED_ENABLE_VLESS="false"
            ;;
        4|ss-plugin|shadowsocks-plugin)
            MAPPED_NODE_TYPE="Shadowsocks-Plugin"
            MAPPED_ENABLE_VLESS="false"
            ;;
        *)
            return 1
            ;;
    esac
    return 0
}

install_v1_cli() {
    local raw_base="${REPO_RAW_BASE:-$DEFAULT_REPO_RAW_BASE}"
    raw_base="${raw_base%/}"

    if [[ -n "$SCRIPT_DIR" && -f "${SCRIPT_DIR}/aiko-server-v1.sh" ]]; then
        cp -f "${SCRIPT_DIR}/aiko-server-v1.sh" "$V1_CLI_PATH"
        chmod +x "$V1_CLI_PATH"
        return 0
    fi

    if curl -fsSL "${raw_base}/v1/aiko-server-v1.sh" -o "$V1_CLI_PATH" && head -n 1 "$V1_CLI_PATH" | grep -q '^#!/bin/bash'; then
        chmod +x "$V1_CLI_PATH"
        return 0
    fi

    echo -e "${yellow}[!] Không tải được aiko-server-v1.sh từ ${raw_base}/v1/aiko-server-v1.sh.${plain}"
    rm -f "$V1_CLI_PATH"
    return 1
}

install_v1_binary() {
    echo -e "${green}=== CÀI ĐẶT AIKO-SERVER V1 (TÁCH RIÊNG SERVICE) ===${plain}"

    rm -rf "$V1_BIN_DIR"
    mkdir -p "$V1_BIN_DIR" "$V1_CONFIG_DIR" "$V1_CERT_DIR"

    local last_version
    last_version=$(curl -Ls "https://api.github.com/repos/AikoPanelv1/Aiko-Server/releases/latest" | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
    if [[ -z "$last_version" ]]; then
        last_version="v1.9.1"
        echo -e "${yellow}Không lấy được bản mới nhất từ GitHub API, dùng mặc định: ${last_version}${plain}"
    else
        echo -e "${cyan}[*] Phiên bản Aiko-Server v1: ${last_version}${plain}"
    fi

    local dl_url="https://github.com/AikoPanelv1/Aiko-Server/releases/download/${last_version}/Aiko-Server-linux-${arch}.zip"
    if ! wget -q --no-check-certificate -O "${V1_BIN_DIR}/Aiko-Server-linux.zip" "$dl_url"; then
        echo -e "${red}Tải ${dl_url} thất bại.${plain}"
        exit 1
    fi

    unzip -o -q "${V1_BIN_DIR}/Aiko-Server-linux.zip" -d "$V1_BIN_DIR"
    rm -f "${V1_BIN_DIR}/Aiko-Server-linux.zip"

    if [[ ! -f "$V1_BIN_PATH" ]]; then
        echo -e "${red}Không tìm thấy binary ${V1_BIN_PATH} sau khi giải nén.${plain}"
        exit 1
    fi
    chmod +x "$V1_BIN_PATH"

    [[ -f "${V1_BIN_DIR}/geoip.dat" ]] && cp -f "${V1_BIN_DIR}/geoip.dat" "${V1_CONFIG_DIR}/"
    [[ -f "${V1_BIN_DIR}/geosite.dat" ]] && cp -f "${V1_BIN_DIR}/geosite.dat" "${V1_CONFIG_DIR}/"

    for cfg in dns.json route.json custom_outbound.json custom_inbound.json AikoBlock; do
        if [[ -f "${V1_BIN_DIR}/${cfg}" && ! -f "${V1_CONFIG_DIR}/${cfg}" ]]; then
            cp "${V1_BIN_DIR}/${cfg}" "${V1_CONFIG_DIR}/"
        fi
    done

    cat <<EOF > "$V1_SERVICE_FILE"
[Unit]
Description=Aiko-Server v1 Service (Web cu)
After=network.target nss-lookup.target
Wants=network.target

[Service]
User=root
Group=root
Type=simple
LimitAS=infinity
LimitRSS=infinity
LimitCORE=infinity
LimitNOFILE=999999
WorkingDirectory=${V1_BIN_DIR}/
ExecStart=${V1_BIN_PATH} --config ${V1_CONFIG_FILE}
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

    install_v1_cli || true
    systemctl daemon-reload
    systemctl enable "$V1_SERVICE" >/dev/null 2>&1
}

append_node_block() {
    local v1_host="$1"
    local v1_key="$2"
    local node_id="$3"
    local node_type="$4"
    local enable_vless="$5"
    local dest_port="$6"
    local cert_mode="$7"
    local cert_domain="$8"
    local cf_email="$9"
    local cf_api_key="${10}"

    cat <<EOF >> "$V1_CONFIG_FILE"
  - PanelType: "AikoPanel"
    ApiConfig:
      ApiHost: "${v1_host}"
      ApiKey: "${v1_key}"
      NodeID: ${node_id}
      NodeType: ${node_type}
      Timeout: 30
      EnableVless: ${enable_vless}
      EnableXTLS: false
      SpeedLimit: ${V1_SPEED_LIMIT:-0}
      DeviceLimit: ${V1_DEVICE_LIMIT:-0}
      RuleListPath: # ${V1_CONFIG_DIR}/rulelist
    ControllerConfig:
      ListenIP: 0.0.0.0
      SendIP: 0.0.0.0
      UpdatePeriodic: 60
      EnableDNS: false
      DNSType: AsIs
      EnableProxyProtocol: false
      DisableSniffing: true
      DynamicSpeedConfig:
        Limit: 0
        WarnTimes: 0
        LimitSpeed: 0
        LimitDuration: 0
      RedisConfig:
        Enable: false
        RedisAddr: 0
        RedisPassword: PASSWORD
        RedisDB: 0
        Timeout: 5
        Expiry: 60
      EnableFallback: false
      FallBackConfigs:
        - SNI:
          Alpn:
          Path:
          Dest: ${dest_port}
          ProxyProtocolVer: 0
      EnableREALITY: false
      CertConfig:
        CertMode: ${cert_mode}
        CertDomain: "${cert_domain}"
        CertFile: ${V1_CERT_DIR}/aiko_server.cert
        KeyFile: ${V1_CERT_DIR}/aiko_server.key
        Provider: cloudflare
        Email: "${cf_email}"
        DNSEnv:
          CLOUDFLARE_EMAIL: "${cf_email}"
          CLOUDFLARE_API_KEY: "${cf_api_key}"
EOF
}

make_config() {
    echo ""
    echo -e "${green}=== CẤU HÌNH NHANH NODE V1 (KIỂU XRAYR2LANDS) ===${plain}"
    echo -e "${yellow}Lưu ý:${plain} Nếu Web mới v3 đang chạy port 443, bạn chỉ cần nhập Node port 80 (CertMode = none) và bỏ trống Node 443."

    local v1_host="${V1_API_HOST:-}"
    local v1_key="${V1_API_KEY:-}"
    local cf_email="${CF_EMAIL:-}"
    local cf_api_key="${CF_API_KEY:-}"

    if [[ -z "$v1_host" ]]; then
        read -rp "Nhập URL Web cũ v1 (ví dụ: https://webcu.com): " v1_host
    fi
    v1_host=$(normalize_host_with_scheme "$v1_host")

    if [[ -z "$v1_key" ]]; then
        read -rp "Nhập ApiKey của Web cũ v1: " v1_key
    fi

    if [[ -z "$v1_host" || -z "$v1_key" ]]; then
        echo -e "${red}Thiếu V1_API_HOST hoặc V1_API_KEY.${plain}"
        exit 1
    fi

    local node_id_80=""
    while [[ ! "$node_id_80" =~ ^[0-9]+$ ]]; do
        read -rp "Nhập Node ID cổng 80 (hoặc cổng không TLS): " node_id_80
        [[ ! "$node_id_80" =~ ^[0-9]+$ ]] && echo -e "${red}Node ID phải là số nguyên.${plain}"
    done

    local raw_type_80=""
    while true; do
        read -rp "Loại Node cổng 80 (0: VLESS, 1: VMess, 2: Trojan, 3: Shadowsocks, 4: Shadowsocks-Plugin) [mặc định 1]: " raw_type_80
        raw_type_80=${raw_type_80:-1}
        if map_node_type "$raw_type_80"; then
            break
        fi
        echo -e "${red}Loại node không hợp lệ. Vui lòng nhập 0-4.${plain}"
    done
    local node_type_80="$MAPPED_NODE_TYPE"
    local enable_vless_80="$MAPPED_ENABLE_VLESS"

    local cert_mode_80=""
    while true; do
        read -rp "CertMode cho Node cổng 80 (none / file / http / dns) [mặc định none]: " cert_mode_80
        cert_mode_80=${cert_mode_80:-none}
        case "$cert_mode_80" in
            none|file|http|dns) break ;;
            *) echo -e "${red}Chỉ hỗ trợ: none, file, http, dns.${plain}" ;;
        esac
    done

    local node_id_443=""
    read -rp "Nhập Node ID cổng 443 (nhấn Enter để BỎ QUA nếu Web mới v3 đang dùng 443): " node_id_443
    local node_type_443="" enable_vless_443="false" cert_mode_443="none"
    if [[ -n "$node_id_443" ]]; then
        if [[ ! "$node_id_443" =~ ^[0-9]+$ ]]; then
            echo -e "${red}Node ID 443 phải là số nguyên.${plain}"
            exit 1
        fi
        local raw_type_443=""
        while true; do
            read -rp "Loại Node cổng 443 (0: VLESS, 1: VMess, 2: Trojan, 3: Shadowsocks, 4: Shadowsocks-Plugin) [mặc định 2]: " raw_type_443
            raw_type_443=${raw_type_443:-2}
            if map_node_type "$raw_type_443"; then
                break
            fi
            echo -e "${red}Loại node không hợp lệ. Vui lòng nhập 0-4.${plain}"
        done
        node_type_443="$MAPPED_NODE_TYPE"
        enable_vless_443="$MAPPED_ENABLE_VLESS"

        while true; do
            read -rp "CertMode cho Node cổng 443 (none / file / http / dns) [mặc định file]: " cert_mode_443
            cert_mode_443=${cert_mode_443:-file}
            case "$cert_mode_443" in
                none|file|http|dns) break ;;
                *) echo -e "${red}Chỉ hỗ trợ: none, file, http, dns.${plain}" ;;
            esac
        done
    fi

    local sub_domain=""
    if [[ "$cert_mode_80" != "none" || ( -n "$node_id_443" && "$cert_mode_443" != "none" ) ]]; then
        read -rp "Nhập Subdomain/Domain cấp SSL: " sub_domain
    fi

    if [[ "$cert_mode_80" == "dns" || ( -n "$node_id_443" && "$cert_mode_443" == "dns" ) ]]; then
        [[ -z "$cf_email" ]] && read -rp "Nhập CLOUDFLARE_EMAIL: " cf_email
        [[ -z "$cf_api_key" ]] && read -rp "Nhập CLOUDFLARE_API_KEY: " cf_api_key
    fi

    if [[ -f "$V1_CONFIG_FILE" ]]; then
        cp -f "$V1_CONFIG_FILE" "${V1_CONFIG_FILE}.bak"
        echo -e "${yellow}Đã sao lưu cấu hình cũ sang ${V1_CONFIG_FILE}.bak${plain}"
    fi

    cat <<EOF > "$V1_CONFIG_FILE"
Log:
  Level: warning
  AccessPath: # ${V1_CONFIG_DIR}/access.log
  ErrorPath: # ${V1_CONFIG_DIR}/error.log
DnsConfigPath: # ${V1_CONFIG_DIR}/dns.json
RouteConfigPath: # ${V1_CONFIG_DIR}/route.json
InboundConfigPath: # ${V1_CONFIG_DIR}/custom_inbound.json
OutboundConfigPath: # ${V1_CONFIG_DIR}/custom_outbound.json
Nodes:
EOF

    append_node_block "$v1_host" "$v1_key" "$node_id_80" "$node_type_80" "$enable_vless_80" "80" "$cert_mode_80" "$sub_domain" "$cf_email" "$cf_api_key"

    if [[ -n "$node_id_443" ]]; then
        append_node_block "$v1_host" "$v1_key" "$node_id_443" "$node_type_443" "$enable_vless_443" "443" "$cert_mode_443" "$sub_domain" "$cf_email" "$cf_api_key"
    fi

    systemctl daemon-reload
    systemctl enable "$V1_SERVICE" >/dev/null 2>&1
    systemctl restart "$V1_SERVICE"
    sleep 2

    if [[ "$(systemctl is-active "$V1_SERVICE" 2>/dev/null)" == "active" ]]; then
        echo -e "${green}[✓] Đã cài đặt và khởi động ${V1_SERVICE} thành công!${plain}"
        echo -e "    File cấu hình : ${V1_CONFIG_FILE}"
        echo -e "    Lệnh quản lý  : aiko-server-v1"
        exit 0
    else
        echo -e "${red}[!] ${V1_SERVICE} chưa khởi động được. Kiểm tra log bằng lệnh: aiko-server-v1 log${plain}"
        exit 1
    fi
}

detect_os_arch
install_deps
install_v1_binary
make_config

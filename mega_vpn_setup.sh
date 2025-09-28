#!/bin/bash
# Script ដំឡើង Multi-Protocol VPN សម្រាប់ Ubuntu (Menu-Driven)

# -----------------
# ១. ការកំណត់ចាប់ផ្តើម
# -----------------
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

clear
echo -e "${GREEN}##### Multi-Protocol VPN Auto Setup Script (Ubuntu) #####${NC}"
echo "---------------------------------------------------------"

if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}❌ សូមដំណើរការ Script នេះជា root user: sudo bash mega_vpn_setup.sh${NC}"
  exit 1
fi

# -----------------
# ២. មុខងារ Setup Core
# -----------------

setup_core() {
    # ទទួលបាន User សម្រាប់ VPN
    read -p "បញ្ចូល Username ថ្មីសម្រាប់ VPN/SSH: " SSH_USER
    read -p "បញ្ចូល Password សម្រាប់ $SSH_USER: " SSH_PASS

    # Update ប្រព័ន្ធ និងដំឡើង Dependencies
    echo -e "${GREEN}>> Updating System និងដំឡើង Core Dependencies...${NC}"
    apt update -y
    apt upgrade -y
    apt install -y dropbear openssh-server ufw net-tools curl wget screen nginx build-essential
    
    # ដំឡើង websocat (ត្រូវប្រើ cargo)
    apt install -y cargo 
    cargo install websocat

    # បង្កើត user សម្រាប់ VPN/SSH
    echo -e "${GREEN}>> កំពុងបង្កើត User: $SSH_USER...${NC}"
    adduser --disabled-password --gecos "" $SSH_USER
    echo "$SSH_USER:$SSH_PASS" | chpasswd

    # កំណត់រចនាសម្ព័ន្ធ Dropbear លើ Port 109 និង 143
    DROPBEAR_CONFIG="/etc/default/dropbear"
    sed -i 's/NO_START=1/NO_START=0/g' $DROPBEAR_CONFIG
    sed -i 's/DROPBEAR_PORT=.*/DROPBEAR_PORT=109/g' $DROPBEAR_CONFIG
    sed -i 's/DROPBEAR_EXTRA_ARGS=.*/DROPBEAR_EXTRA_ARGS="-p 109 -p 143"/g' $DROPBEAR_CONFIG
    systemctl restart dropbear
}

setup_openvpn() {
    echo -e "${GREEN}>> កំពុងដំឡើង OpenVPN ដោយប្រើ Nyr's Script...${NC}"
    wget https://git.io/vpn -O openvpn-install.sh
    chmod +x openvpn-install.sh
    
    # ដំណើរការ script OpenVPN ។ វានឹងសួរអ្នកនូវសំណួរជាបន្តបន្ទាប់។
    ./openvpn-install.sh
    rm -f openvpn-install.sh
}

setup_ssl() {
    read -p "សូមបញ្ចូល Domain Name របស់អ្នក (ត្រូវតែភ្ជាប់ទៅ IP នេះ): " DOMAIN
    read -p "បញ្ចូល Email សម្រាប់ Certbot (Let's Encrypt): " CERT_EMAIL
    
    if [ -z "$DOMAIN" ] || [ -z "$CERT_EMAIL" ]; then
        echo -e "${RED}❌ Domain ឬ Email មិនអាចទទេបានទេ។ ការដំឡើងត្រូវបានលុបចោល។${NC}"
        exit 1
    fi

    echo -e "${GREEN}>> កំពុងដំឡើង SSL/TLS Certificate...${NC}"
    snap install core; snap refresh core
    snap install --classic certbot
    ln -s /snap/bin/certbot /usr/bin/certbot

    # ទទួលបាន SSL Certificate
    certbot certonly --webroot -w /var/www/html -d $DOMAIN --email $CERT_EMAIL --agree-tos --non-interactive

    CERT_PATH="/etc/letsencrypt/live/$DOMAIN"
    if [ ! -d "$CERT_PATH" ]; then
        echo -e "${RED}❌ ការទទួលបាន SSL Certificate បរាជ័យ។ សូមពិនិត្យមើល DNS របស់ Domain.${NC}"
        exit 1
    fi

    # កំណត់ SSH WS Service លើ Port 443 (SSL/TLS)
    echo -e "${GREEN}>> កំពុងកំណត់ SSH WS លើ Port 443...${NC}"
    WS_SERVICE_FILE="/etc/systemd/system/ssh-ws.service"
    echo "[Unit]
Description=SSH WebSocket Proxy SSL/TLS
After=network.target

[Service]
ExecStart=/usr/bin/websocat -b --ws-crlf --cert $CERT_PATH/fullchain.pem --key $CERT_PATH/privkey.pem ws-l:0.0.0.0:443 tcp:127.0.0.1:22
Restart=always
User=root
StandardOutput=syslog
StandardError=syslog
SyslogIdentifier=ssh-ws-443

[Install]
WantedBy=multi-user.target" | tee $WS_SERVICE_FILE > /dev/null
    
    systemctl daemon-reload
    systemctl enable ssh-ws
    systemctl start ssh-ws

    # កំណត់ UFW
    ufw allow 443/tcp
}

setup_non_ssl() {
    # កំណត់ SSH WS Service លើ Port 80 (Non-SSL)
    echo -e "${GREEN}>> កំពុងកំណត់ SSH WS លើ Port 80...${NC}"
    WS_SERVICE_FILE="/etc/systemd/system/ssh-ws.service"
    echo "[Unit]
Description=SSH WebSocket Proxy Port 80
After=network.target

[Service]
ExecStart=/usr/bin/websocat -b --ws-crlf ws-l:0.0.0.0:80 tcp:127.0.0.1:22
Restart=always
User=root
StandardOutput=syslog
StandardError=syslog
SyslogIdentifier=ssh-ws-80

[Install]
WantedBy=multi-user.target" | tee $WS_SERVICE_FILE > /dev/null

    systemctl daemon-reload
    systemctl enable ssh-ws
    systemctl start ssh-ws

    # កំណត់ UFW
    ufw allow 80/tcp
}

# -----------------
# ៣. Main Menu
# -----------------
main_menu() {
    echo ""
    echo -e "${YELLOW}សូមជ្រើសរើសជម្រើសការដំឡើង SSH WebSocket:${NC}"
    echo "1) Full Security: SSH WS លើ Port 443 (ត្រូវការ Domain និង SSL/TLS)"
    echo "2) Basic WS: SSH WS លើ Port 80 (ប្រើ IP ឬ Domain ដោយគ្មាន SSL)"
    echo "3) ចេញពី Script"
    
    read -p "បញ្ចូលលេខ (1-3): " choice

    case $choice in
        1)
            setup_core
            setup_ssl
            setup_openvpn
            final_summary 443
            ;;
        2)
            setup_core
            setup_non_ssl
            setup_openvpn
            final_summary 80
            ;;
        3)
            echo -e "${YELLOW}ការដំឡើងត្រូវបានលុបចោល។ អរគុណ!${NC}"
            exit 0
            ;;
        *)
            echo -e "${RED}ជម្រើសមិនត្រឹមត្រូវ។ សូមព្យាយាមម្តងទៀត។${NC}"
            main_menu
            ;;
    esac
}

# -----------------
# ៤. សង្ខេបចុងក្រោយ
# -----------------
final_summary() {
    WS_PORT=$1
    SERVER_IP=$(hostname -I | awk '{print $1}')

    # កំណត់ UFW ចុងក្រោយ
    ufw allow 22/tcp 
    ufw allow 109/tcp 
    ufw allow 143/tcp 
    ufw allow 1194/udp # OpenVPN Port
    ufw --force enable

    echo ""
    echo "========================================================"
    echo -e "${GREEN}##### ការដំឡើង Multi-Protocol VPN បានបញ្ចប់! #####${NC}"
    echo "========================================================"
    echo "IP Address: $SERVER_IP"
    
    if [ "$WS_PORT" == "443" ]; then
        echo "Domain: $DOMAIN"
    fi
    echo "--------------------------------------------------------"
    echo -e "${GREEN}--- SSH/Dropbear Account ---${NC}"
    echo "Username: $SSH_USER"
    echo "Password: $SSH_PASS"
    echo "Port: 22 (SSH), 109/143 (Dropbear)"
    echo "--------------------------------------------------------"
    echo -e "${GREEN}--- SSH WebSocket (WS) Host ---${NC}"
    if [ "$WS_PORT" == "443" ]; then
        echo "WS Protocol: SSH/WS/TLS (SSL)"
        echo "WS Host: $DOMAIN"
        echo "WS Port: 443 (TCP)"
    else
        echo "WS Protocol: SSH/WS (Non-SSL)"
        echo "WS Host: $SERVER_IP"
        echo "WS Port: 80 (TCP)"
    fi
    echo "--------------------------------------------------------"
    echo -e "${GREEN}--- OpenVPN Configuration ---${NC}"
    echo "OpenVPN Port: 1194 (UDP)"
    echo "Client Config: ឯកសារ .ovpn របស់អ្នកមានទីតាំងនៅក្នុង /root/ "
    echo "--------------------------------------------------------"
    echo -e "${YELLOW}សូមចាប់ផ្តើម VPS ឡើងវិញ (reboot) ដើម្បីធានាថា Service ទាំងអស់ដំណើរការល្អ។${NC}"
    echo "ប្រើ SSH User ($SSH_USER) ដើម្បីចូលទៅកាន់ Server វិញ!"
}

# -----------------
# ៥. ដំណើរការ Menu
# -----------------
main_menu

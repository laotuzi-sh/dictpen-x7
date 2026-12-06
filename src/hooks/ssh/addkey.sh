#!/bin/sh
# 追加用户公钥到 authorized_keys (幂等)
KEY='ssh-ed25519 <PUBLIC_KEY_REDACTED> <USER>@<HOST_NAME>'
mkdir -p /userdisk/ssh
touch /userdisk/ssh/authorized_keys
if grep -q '<PUBLIC_KEY_BODY_REDACTED>' /userdisk/ssh/authorized_keys; then
    echo "already present"
else
    echo "$KEY" >> /userdisk/ssh/authorized_keys
    echo "appended"
fi
chmod 600 /userdisk/ssh/authorized_keys
echo "--- authorized_keys ---"
cat /userdisk/ssh/authorized_keys
echo "--- count ---"
grep -c 'ssh-ed25519' /userdisk/ssh/authorized_keys

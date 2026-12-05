@echo off
ssh -o ConnectTimeout=8 -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -p 2222 -i "<PROJECT_ROOT>\ssh\id_ed25519" root@<DEVICE_IP> %*

@echo off
scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -P 2222 -i "<PROJECT_ROOT>\ssh\id_ed25519" %*

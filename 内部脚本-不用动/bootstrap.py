#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
全自动引导服务器部署。

做的事：
  1. 用 00-先填这个-服务器地址和密码.env 里的 IP + root 密码（或已有密钥）登录
  2. 把 01-第一步-部署服务器-手动版.sh / templates / 00-先填这个-服务器地址和密码.env 传到 /root/deploy
  3. 如果有本机 SSH 密钥，先把公钥写进 authorized_keys（这样服务器脚本才敢禁密码）
  4. 远程执行 01-第一步-部署服务器-手动版.sh，实时打印输出
  5. 把生成的 01-服务器参数-自动生成勿改.env 拉回本地包目录

  python tools/bootstrap.py            # 真跑
  python tools/bootstrap.py --dry-run  # 只连上去看看，不动服务器
"""
import argparse
import io
import os
import posixpath
import sys

try:
    import paramiko
except ImportError:
    sys.exit("需要 paramiko：python -m pip install paramiko")

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:  # noqa: BLE001
    pass

PKG = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REMOTE_DIR = "/root/deploy"
LOCAL_KEY = os.path.expanduser(r"~\.ssh\vps_ed25519")

UPLOAD = [
    "01-第一步-部署服务器-手动版.sh",
    "00-先填这个-服务器地址和密码.env",
    "配置模板/sing-box.json.tpl",
]


def read_env(*names):
    out = {}
    for name in names:
        path = os.path.join(PKG, name)
        if not os.path.exists(path):
            continue
        with io.open(path, encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                out[k.strip()] = v.strip()
    return out


def say(msg):
    print(f"[bootstrap] {msg}", flush=True)


def warn(msg):
    print(f"[warn] {msg}", flush=True)


def connect(env):
    host = env.get("SERVER_IP", "").strip()
    port = int(env.get("SSH_PORT") or 22)
    password = env.get("ROOT_PASSWORD", "").strip()
    if not host:
        sys.exit("00-先填这个-服务器地址和密码.env 里 SERVER_IP 为空")

    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())

    if os.path.exists(LOCAL_KEY):
        try:
            key = paramiko.Ed25519Key.from_private_key_file(LOCAL_KEY)
            client.connect(host, port=port, username="root", pkey=key, timeout=20,
                           look_for_keys=False, allow_agent=False)
            say(f"已用密钥登录 {host}:{port}")
            return client, host, port, True
        except Exception as exc:  # noqa: BLE001
            warn(f"密钥登录失败（{type(exc).__name__}），改用密码")

    if not password:
        sys.exit("没有可用密钥，且 00-先填这个-服务器地址和密码.env 里 ROOT_PASSWORD 为空")

    client.connect(host, port=port, username="root", password=password, timeout=20,
                   look_for_keys=False, allow_agent=False)
    say(f"已用密码登录 {host}:{port}")
    return client, host, port, False


def push_pubkey(client):
    pub_path = LOCAL_KEY + ".pub"
    if not os.path.exists(pub_path):
        warn(f"没有 {pub_path}，跳过公钥安装（服务器脚本会因此不禁密码）")
        return False
    with io.open(pub_path, encoding="utf-8") as fh:
        pub = fh.read().strip()
    cmd = (
        "mkdir -p /root/.ssh && chmod 700 /root/.ssh && "
        "touch /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys && "
        f"grep -qxF '{pub}' /root/.ssh/authorized_keys || echo '{pub}' >> /root/.ssh/authorized_keys; "
        "wc -l < /root/.ssh/authorized_keys"
    )
    stdin, stdout, stderr = client.exec_command(cmd, timeout=30)
    out = stdout.read().decode(errors="replace").strip()
    err = stderr.read().decode(errors="replace").strip()
    if err:
        warn(f"公钥安装：{err[:120]}")
    say(f"authorized_keys 现有 {out or '?'} 行")
    return True


def upload(client, files):
    sftp = client.open_sftp()
    client.exec_command(f"mkdir -p {REMOTE_DIR}/templates", timeout=20)
    for rel in files:
        local = os.path.join(PKG, rel.replace("/", os.sep))
        if not os.path.exists(local):
            warn(f"缺少 {rel}，跳过")
            continue
        remote = posixpath.join(REMOTE_DIR, rel)
        sftp.put(local, remote)
        say(f"上传 {rel}  ({os.path.getsize(local)} B)")
    sftp.close()


def run_remote(client):
    say("远程执行 01-第一步-部署服务器-手动版.sh（可能需要 1-3 分钟）")
    cmd = f"cd {REMOTE_DIR} && chmod +x 01-第一步-部署服务器-手动版.sh && bash 01-第一步-部署服务器-手动版.sh 2>&1"
    stdin, stdout, stderr = client.exec_command(cmd, timeout=900, get_pty=False)
    for line in iter(stdout.readline, ""):
        if line:
            print("  " + line.rstrip(), flush=True)
    code = stdout.channel.recv_exit_status()
    err = stderr.read().decode(errors="replace").strip()
    if err:
        warn(err[:400])
    say(f"远程退出码 {code}")
    return code


def fetch_info(client):
    sftp = client.open_sftp()
    remote = posixpath.join(REMOTE_DIR, "01-服务器参数-自动生成勿改.env")
    local = os.path.join(PKG, "01-服务器参数-自动生成勿改.env")
    try:
        sftp.get(remote, local)
        say(f"已取回 01-服务器参数-自动生成勿改.env -> {local}")
    except IOError:
        warn("服务器上没有 01-服务器参数-自动生成勿改.env，部署可能失败了")
    sftp.close()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    env = read_env("00-先填这个-服务器地址和密码.env", "01-服务器参数-自动生成勿改.env")
    client, host, port, used_key = connect(env)
    try:
        stdin, stdout, _ = client.exec_command("hostname; cat /etc/os-release | head -2", timeout=20)
        info = stdout.read().decode(errors="replace").strip()
        say("远端信息：\n  " + info.replace("\n", "\n  "))

        if args.dry_run:
            say("dry-run：不传文件、不执行")
            return

        push_pubkey(client)
        upload(client, UPLOAD)
        code = run_remote(client)
        if code == 0:
            fetch_info(client)
            say("完成。下一步：跑 2-PC部署.ps1")
        else:
            warn("部署脚本非 0 退出，请检查上面的输出")
    finally:
        client.close()


if __name__ == "__main__":
    main()

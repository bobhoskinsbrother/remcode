FROM alpine:3.22

RUN apk add --no-cache openssh tmux bash python3 util-linux shadow \
 && adduser -D -s /bin/bash owner \
 && echo 'owner:hunter2' | chpasswd \
 && mkdir -p /home/owner/Code/api /home/owner/Code/web \
 && chown -R owner:owner /home/owner \
 && ssh-keygen -A

COPY sshd_config /etc/ssh/sshd_config
COPY stand-ins/claude /usr/local/bin/claude
COPY stand-ins/opencode /usr/local/bin/opencode
RUN chmod +x /usr/local/bin/claude /usr/local/bin/opencode
COPY --chmod=755 stand-ins/codex /usr/local/bin/codex

EXPOSE 22
CMD ["/usr/sbin/sshd", "-D", "-e"]

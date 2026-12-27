#include "Host.h"
#include <arpa/inet.h>
#include <ctype.h>
#include <libproc.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/proc_info.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <unistd.h>

ACGauge ac_gauge(void) {
    ACGauge x = {0};
    size_t n = sizeof(x.total);
    sysctlbyname("hw.memsize", &x.total, &n, NULL, 0);
    struct xsw_usage s = {0};
    n = sizeof(s);
    sysctlbyname("vm.swapusage", &s, &n, NULL, 0);
    x.swap = s.xsu_used;
    n = sizeof(x.pressure);
    sysctlbyname("kern.memorystatus_vm_pressure_level", &x.pressure, &n, NULL, 0);
    host_t host = mach_host_self();
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    host_cpu_load_info_data_t t = {0};
    host_statistics(host, HOST_CPU_LOAD_INFO, (host_info_t)&t, &count);
    x.active = (uint64_t)t.cpu_ticks[0] + t.cpu_ticks[1] + t.cpu_ticks[3];
    x.idle = t.cpu_ticks[2];
    vm_statistics64_data_t v = {0};
    count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&v, &count) == KERN_SUCCESS) {
        uint64_t page = getpagesize();
        x.compressed = page * v.compressor_page_count;
        uint64_t avail = page * ((uint64_t)v.free_count + v.external_page_count + v.purgeable_count);
        x.used = x.total > avail ? x.total - avail : 0;
    }
    mach_port_deallocate(mach_task_self(), host);
    return x;
}
static int isuuid(const char *s) {
    if (strlen(s) != 36)
        return 0;
    for (int i = 0; i < 36; i++)
        if ((i == 8 || i == 13 || i == 18 || i == 23) ? s[i] != '-' : !isxdigit((unsigned char)s[i]))
            return 0;
    return 1;
}
// Copy only a validated thread UUID and a workload category. Never expose environ or argv to the UI.
static void classify(ACRow *r) {
    int mib[3] = {CTL_KERN, KERN_PROCARGS2, r->pid};
    size_t n = 1024 * 1024;
    char *buf = malloc(n);
    if (!buf)
        return;
    if (sysctl(mib, 3, buf, &n, NULL, 0) || n <= sizeof(int)) {
        free(buf);
        return;
    }
    int argc = 0;
    memcpy(&argc, buf, sizeof(int));
    char *p = buf + sizeof(int), *end = buf + n;
    p += strnlen(p, end - p);
    while (p < end && !*p)
        p++;
    int next = 0, isnode = strstr(r->name, "node") != NULL;
    for (int i = 0; i < argc && p < end; i++) {
        size_t len = strnlen(p, end - p);
        if (p + len >= end)
            break;
        if (i == 0 && isnode) {
            if (!strncmp(p, "next-server (v", 14))
                r->kind = 1;
            if (!strncmp(p, "next-build (v", 13))
                r->kind = 2;
            if (strstr(p, "vitest"))
                r->kind = 3;
        }
        if (isnode && i < 9 && len < 650) {
            if (strstr(p, "/next/dist/bin/next") || strstr(p, "/.bin/next"))
                next = 1;
            if (next && !strcmp(p, "dev"))
                r->kind = 5;
            if (next && !strcmp(p, "build"))
                r->kind = 2;
            if (strstr(p, "/vitest/") || strstr(p, "/jest/bin/") || strstr(p, "/.bin/vitest"))
                r->kind = 3;
        }
        p += len + 1;
    }
    while (p < end && !*p)
        p++;
    while (p < end && *p) {
        size_t len = strnlen(p, end - p);
        if (p + len >= end)
            break;
        const char *value = NULL;
        if (!strncmp(p, "CODEX_THREAD_ID=", 16))
            value = p + 16;
        if (!strncmp(p, "CLAUDE_CODE_SESSION_ID=", 23))
            value = p + 23;
        if (value && isuuid(value)) {
            strlcpy(r->ident, value, sizeof(r->ident));
            break;
        }
        p += len + 1;
    }
    memset_s(buf, n, 0, n);
    free(buf);
}
static void ports(ACRow *r) {
    int size = proc_pidinfo(r->pid, PROC_PIDLISTFDS, 0, NULL, 0);
    if (size <= 0 || size > 8000000)
        return;
    size += sizeof(struct proc_fdinfo) * 64;
    struct proc_fdinfo *fds = malloc(size);
    if (!fds)
        return;
    int got = proc_pidinfo(r->pid, PROC_PIDLISTFDS, 0, fds, size);
    int bad = got <= 0 || got >= size;
    unsigned short active[1024];
    int count = 0;
    for (int j = 0; j < got / (int)sizeof(*fds); j++) {
        if (fds[j].proc_fdtype != PROX_FDTYPE_SOCKET)
            continue;
        struct socket_fdinfo a = {0};
        if (proc_pidfdinfo(r->pid, fds[j].proc_fd, PROC_PIDFDSOCKETINFO, &a, sizeof(a)) != sizeof(a)) {
            bad = 1;
            continue;
        }
        if (a.psi.soi_kind != SOCKINFO_TCP)
            continue;
        struct tcp_sockinfo tcp = a.psi.soi_proto.pri_tcp;
        unsigned short port = ntohs((uint16_t)tcp.tcpsi_ini.insi_lport);
        if (tcp.tcpsi_state == TSI_S_LISTEN) {
            if (r->port && port != r->port)
                bad = 1;
            r->port = port;
        }
        if (tcp.tcpsi_state == TSI_S_ESTABLISHED) {
            if (count < 1024)
                active[count++] = port;
            else
                bad = 1;
        }
    }
    for (int j = 0; j < count; j++)
        if (active[j] == r->port)
            r->clients++;
    if (bad)
        r->clients = -1;
    free(fds);
}
// A generic Apple VM can also be Windows or another guest. Only return a
// boolean from this check. No disk paths are passed to the interface.
static int docker_vm(int pid) {
    struct proc_fdinfo files[512];
    int n = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, files, sizeof(files));
    for (int i = 0; i < n / (int)sizeof(*files); i++) {
        if (files[i].proc_fdtype != PROX_FDTYPE_VNODE)
            continue;
        struct vnode_fdinfowithpath f = {0};
        if (proc_pidfdinfo(pid, files[i].proc_fd, PROC_PIDFDVNODEPATHINFO, &f, sizeof(f)) != sizeof(f))
            continue;
        const char *path = f.pvip.vip_path;
        const char *file = strrchr(path, '/');
        if (file && (!strcmp(file, "/Docker.raw") || !strcmp(file, "/Docker.qcow2")))
            return 1;
    }
    return 0;
}
static int row(int pid, ACRow *r) {
    struct proc_bsdinfo b = {0};
    if (pid <= 1 || proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &b, sizeof(b)) != sizeof(b) ||
        b.pbi_uid != getuid())
        return 0;
    r->pid = pid;
    r->parent = b.pbi_ppid;
    r->born = (uint64_t)b.pbi_start_tvsec * 1000000 + b.pbi_start_tvusec;
    const char *name = b.pbi_name[0] ? b.pbi_name : b.pbi_comm;
    strlcpy(r->name, name, sizeof(r->name));
    if (!strncmp(name, "next-server", 11))
        r->kind = 1;
    else if (!strncmp(name, "next-build", 10) || !strcmp(name, "xcodebuild"))
        r->kind = 2;
    else if (strstr(name, "vitest") || !strcmp(name, "jest"))
        r->kind = 3;
    else if (strstr(name, "com.apple.Virtualization"))
        r->kind = 4;
    if (r->kind != 4 && (strstr(name, "node") || strstr(name, "next-") || strstr(name, "vitest") ||
                         strstr(name, "python") || strstr(name, "Python") || strstr(name, "claude") ||
                         strstr(name, "codex") || strstr(name, "swift") || strstr(name, "cargo") ||
                         strstr(name, "npm") || strstr(name, "esbuild") || !strcmp(name, "go") ||
                         !strcmp(name, "bun") || !strcmp(name, "deno") || !strcmp(name, "ruby") ||
                         strstr(name, "playwright") || strstr(name, "test") || strstr(name, "xcodebuild")))
        classify(r);
    if (r->kind || r->ident[0] || strstr(name, "node") || strstr(name, "codex") || strstr(name, "claude")) {
        struct proc_vnodepathinfo v = {0};
        if (proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &v, sizeof(v)) == sizeof(v))
            strlcpy(r->cwd, v.pvi_cdir.vip_path, sizeof(r->cwd));
    }
    if (r->kind == 1)
        ports(r);
    struct rusage_info_v4 ru = {0};
    if (!proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&ru)) {
        mach_timebase_info_data_t t;
        mach_timebase_info(&t);
        r->ns = (uint64_t)((long double)(ru.ri_user_time + ru.ri_system_time) * t.numer / t.denom);
        r->bytes = ru.ri_phys_footprint;
        r->measured = 1;
    }
    return 1;
}
int ac_rows(ACRow *rows, int limit) {
    int ids[8192];
    int total = proc_listallpids(ids, sizeof(ids)), n = 0;
    for (int j = 0; j < total && j < 8192 && n < limit; j++) {
        ACRow r = {0};
        if (!row(ids[j], &r))
            continue;
        if (r.kind == 4)
            r.dockerVM = docker_vm(r.pid);
        rows[n++] = r;
    }
    return n;
}
int ac_verify(int pid, uint64_t born, int port, int allowClients) {
    ACRow r = {0};
    return port > 0 && row(pid, &r) && r.born == born && r.kind == 1 && r.port == port &&
           (allowClients || !r.clients);
}
int ac_stop(int pid, uint64_t born, int port) {
    return ac_verify(pid, born, port, 0) && kill(pid, SIGTERM) == 0;
}

// Config changes may affect several listeners sharing the same working directory.
int ac_verify_group(int pid, uint64_t born, int port, const char *cwd) {
    if (!cwd || cwd[0] != '/' || port <= 0)
        return 0;
    int ids[8192], match = 0, total = proc_listallpids(ids, sizeof(ids));
    if (total <= 0 || total >= 8192)
        return 0;
    for (int i = 0; i < total; i++) {
        ACRow r = {0};
        if (!row(ids[i], &r) || r.kind != 1)
            continue;
        if (!r.cwd[0])
            return 0;
        if (strcmp(r.cwd, cwd) != 0)
            continue;
        if (r.clients != 0 || r.port <= 0)
            return 0;
        if (r.pid == pid && r.born == born && r.port == port) {
            ACRow launcher = {0};
            if (!row(r.parent, &launcher) || launcher.kind != 5)
                return 0;
            match = 1;
        }
    }
    return match && ac_verify(pid, born, port, 0);
}

// album.c - 词典笔相册服务（8080）：查看 / 下载 / 删除
// 路由: / 相册页 | /t/<name> 缩略图 | /p/<name> 查看图片 | /d/<name> 下载
//       /v/<name> 视频 | /view?f=<name> 大图页 | POST /del 删除(f=名称,t=p|v)
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <sys/stat.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <netinet/in.h>
#include <signal.h>
#include <time.h>
#include <ctype.h>
#include <errno.h>

#define PHOTOS "/userdisk/photos"
#define VIDEOS "/userdisk/videos"
#define THUMBS "/userdisk/cam/thumbs"

static int is_img(const char *n) {
    const char *e = strrchr(n, '.');
    if (!e) return 0;
    return !strcasecmp(e, ".jpg") || !strcasecmp(e, ".jpeg") || !strcasecmp(e, ".png");
}
static int is_vid(const char *n) {
    const char *e = strrchr(n, '.');
    return e && !strcasecmp(e, ".mp4");
}
static int safe_name(const char *n) {
    if (!*n || !strcmp(n, ".") || !strcmp(n, "..")) return 0;
    for (const char *p = n; *p; p++)
        if (!isalnum((unsigned char)*p) && *p != '.' && *p != '_' && *p != '-') return 0;
    return 1;
}
static void urlenc(char *dst, const char *src, size_t cap) {
    size_t o = 0;
    for (const char *p = src; *p && o + 4 < cap; p++) {
        if (isalnum((unsigned char)*p) || *p == '.' || *p == '_' || *p == '-') dst[o++] = *p;
        else o += snprintf(dst + o, cap - o, "%%%02X", (unsigned char)*p);
    }
    dst[o] = 0;
}
static const char *ctype(const char *n) {
    const char *e = strrchr(n, '.');
    if (!e) return "application/octet-stream";
    if (!strcasecmp(e, ".jpg") || !strcasecmp(e, ".jpeg")) return "image/jpeg";
    if (!strcasecmp(e, ".png")) return "image/png";
    if (!strcasecmp(e, ".mp4")) return "video/mp4";
    return "application/octet-stream";
}
static void hdr(int fd, const char *status, const char *ct, long len) {
    char b[512];
    int n = snprintf(b, sizeof(b),
        "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %ld\r\n"
        "Cache-Control: no-cache\r\nConnection: close\r\n\r\n", status, ct, len);
    write(fd, b, n);
}
static void redirect_home(int fd) {
    const char *r = "HTTP/1.1 303 See Other\r\nLocation: /\r\nContent-Length: 0\r\n"
                    "Cache-Control: no-cache\r\nConnection: close\r\n\r\n";
    write(fd, r, strlen(r));
}
static void send_file(int fd, const char *path, const char *ct, int attach, const char *rng) {
    int f = open(path, O_RDONLY);
    if (f < 0) { hdr(fd, "404 Not Found", "text/plain", 9); write(fd, "not found", 9); return; }
    struct stat st;
    fstat(f, &st);
    long start = 0, end = st.st_size - 1;
    int partial = 0;
    if (rng && !strncmp(rng, "bytes=", 6)) {
        char *dash = strchr(rng + 6, '-');
        if (dash) {
            start = atol(rng + 6);
            if (dash[1]) end = atol(dash + 1);
            if (start < 0) start = 0;
            if (end >= st.st_size) end = st.st_size - 1;
            if (start <= end) partial = 1;
            else { close(f); hdr(fd, "416 Range Not Satisfiable", "text/plain", 0); return; }
        }
    }
    char b[640];
    int n;
    if (partial) {
        n = snprintf(b, sizeof(b), "HTTP/1.1 206 Partial Content\r\nContent-Type: %s\r\n"
            "Content-Length: %ld\r\nContent-Range: bytes %ld-%ld/%ld\r\n"
            "Accept-Ranges: bytes\r\nConnection: close\r\n\r\n",
            ct, end - start + 1, start, end, (long)st.st_size);
    } else {
        n = snprintf(b, sizeof(b), "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %ld\r\n"
            "Accept-Ranges: bytes\r\n%sConnection: close\r\n\r\n",
            ct, (long)st.st_size,
            attach ? "Content-Disposition: attachment\r\n" : "");
    }
    write(fd, b, n);
    lseek(f, start, SEEK_SET);
    long left = end - start + 1;
    char buf[65536];
    while (left > 0) {
        ssize_t r = read(f, buf, left > (long)sizeof(buf) ? sizeof(buf) : (size_t)left);
        if (r <= 0) break;
        if (write(fd, buf, r) != r) break;
        left -= r;
    }
    close(f);
}
struct ent { char name[256]; time_t mt; long sz; };
static int cmp(const void *a, const void *b) {
    const struct ent *x = a, *y = b;
    return (y->mt > x->mt) - (y->mt < x->mt);
}
static int list_dir(const char *dir, struct ent *out, int max, int want_img) {
    DIR *d = opendir(dir);
    if (!d) return 0;
    struct dirent *de;
    int n = 0;
    while ((de = readdir(d)) && n < max) {
        if (!want_img ? !is_vid(de->d_name) : !is_img(de->d_name)) continue;
        char p[512];
        snprintf(p, sizeof(p), "%s/%s", dir, de->d_name);
        struct stat st;
        if (stat(p, &st)) continue;
        snprintf(out[n].name, sizeof(out[n].name), "%s", de->d_name);
        out[n].mt = st.st_mtime; out[n].sz = st.st_size; n++;
    }
    closedir(d);
    qsort(out, n, sizeof(out[0]), cmp);
    return n;
}
static int del_file(const char *name, int vid) {
    if (!safe_name(name)) return -1;
    char p[512];
    snprintf(p, sizeof(p), "%s/%s", vid ? VIDEOS : PHOTOS, name);
    int rc = unlink(p);
    char base[256];
    snprintf(base, sizeof(base), "%s", name);
    char *d = strrchr(base, '.');
    if (d) *d = 0;
    char t[512];
    snprintf(t, sizeof(t), THUMBS "/%s.jpg", base);
    unlink(t);
    return rc;
}
static void gallery(int fd) {
    static char html[262144];
    int o = 0;
    o += snprintf(html + o, sizeof(html) - o,
        "<!doctype html><html><head><meta charset=utf-8>"
        "<meta name=viewport content='width=device-width,initial-scale=1'>"
        "<title>词典笔相册</title><style>"
        "body{background:#0f1216;color:#e8ecf1;font-family:system-ui,sans-serif;margin:0;padding:14px}"
        "h1{font-size:19px;margin:4px 0 14px}h2{font-size:14px;color:#8b95a1;margin:18px 0 8px}"
        ".g{display:grid;grid-template-columns:repeat(auto-fill,minmax(140px,1fr));gap:8px}"
        ".c{background:#171c22;border-radius:10px;overflow:hidden}"
        ".c img{width:100%%;display:block;aspect-ratio:3/4;object-fit:cover}"
        ".m{padding:6px 8px;font-size:11px;color:#9aa4ae;display:flex;justify-content:space-between;align-items:center}"
        ".m form{margin:0}.m button{background:none;border:0;color:#e0685e;font-size:12px;padding:0 0 0 8px}"
        "a{color:inherit;text-decoration:none}.v{padding:22px 10px;text-align:center;font-size:13px}"
        "</style></head><body><h1>词典笔相册</h1>");
    static struct ent e[200];
    int n = list_dir(PHOTOS, e, 200, 1);
    o += snprintf(html + o, sizeof(html) - o, "<h2>照片 %d 张</h2><div class=g>", n);
    for (int i = 0; i < n; i++) {
        char u[600]; urlenc(u, e[i].name, sizeof(u));
        o += snprintf(html + o, sizeof(html) - o,
            "<div class=c><a href='/view?f=%s'><img loading=lazy src='/t/%s'></a>"
            "<div class=m><span>%s</span><span>%ldK</span>"
            "<form method=post action=/del onsubmit=\"return confirm('删除这张照片？')\">"
            "<input type=hidden name=f value='%s'><input type=hidden name=t value=p>"
            "<button>删</button></form></div></div>",
            u, u, e[i].name, e[i].sz / 1024, e[i].name);
    }
    o += snprintf(html + o, sizeof(html) - o, "</div>");
    n = list_dir(VIDEOS, e, 200, 0);
    o += snprintf(html + o, sizeof(html) - o, "<h2>视频 %d 个</h2><div class=g>", n);
    for (int i = 0; i < n; i++) {
        char u[600]; urlenc(u, e[i].name, sizeof(u));
        o += snprintf(html + o, sizeof(html) - o,
            "<div class=c><a href='/v/%s'><div class=v>&#9654; 播放</div></a>"
            "<div class=m><span>%s</span><span>%ldK</span>"
            "<form method=post action=/del onsubmit=\"return confirm('删除这个视频？')\">"
            "<input type=hidden name=f value='%s'><input type=hidden name=t value=v>"
            "<button>删</button></form></div></div>",
            u, e[i].name, e[i].sz / 1024, e[i].name);
    }
    o += snprintf(html + o, sizeof(html) - o, "</div></body></html>");
    hdr(fd, "200 OK", "text/html; charset=utf-8", o);
    write(fd, html, o);
}
static void viewpage(int fd, const char *name) {
    char u[600]; urlenc(u, name, sizeof(u));
    char html[3072];
    int o = snprintf(html, sizeof(html),
        "<!doctype html><html><head><meta charset=utf-8>"
        "<meta name=viewport content='width=device-width,initial-scale=1'>"
        "<style>body{background:#0f1216;margin:0;color:#e8ecf1;font-family:system-ui}"
        "img{width:100%%;display:block}a{display:block;padding:13px;text-align:center;"
        "color:#4da3ff;text-decoration:none;font-size:15px}"
        "form{margin:0}button{display:block;width:100%%;padding:13px;background:none;border:0;"
        "color:#e0685e;font-size:15px;font-family:inherit}</style></head><body>"
        "<img src='/p/%s'><a href='/d/%s' download>下载原图</a>"
        "<form method=post action=/del onsubmit=\"return confirm('删除这张照片？')\">"
        "<input type=hidden name=f value='%s'><input type=hidden name=t value=p>"
        "<button>删除照片</button></form>"
        "<a href='/'>返回相册</a></body></html>",
        u, u, name);
    hdr(fd, "200 OK", "text/html; charset=utf-8", o);
    write(fd, html, o);
}
static void thumb(int fd, const char *name) {
    char src[512], dst[512], tmp[512], base[256];
    snprintf(src, sizeof(src), PHOTOS "/%s", name);
    snprintf(base, sizeof(base), "%s", name);
    char *dot = strrchr(base, '.');
    if (dot) *dot = 0;
    snprintf(dst, sizeof(dst), THUMBS "/%s.jpg", base);
    if (access(dst, F_OK)) {
        mkdir(THUMBS, 0755);
        snprintf(tmp, sizeof(tmp), THUMBS "/.%s.%d.tmp", base, (int)getpid());
        pid_t p = fork();
        if (p == 0) {
            execlp("ffmpeg", "ffmpeg", "-y", "-v", "error", "-i", src,
                   "-vf", "scale=320:-1", "-q:v", "5", "-f", "image2", tmp, (char *)NULL);
            _exit(127);
        }
        /* SIGCHLD 被忽略，无法 waitpid，改为等待输出文件出现 */
        for (int i = 0; i < 100 && access(tmp, F_OK); i++) usleep(100000);
        rename(tmp, dst);
    }
    send_file(fd, dst, "image/jpeg", 0, NULL);
}
static void handle(int c) {
    char req[4096];
    int n = read(c, req, sizeof(req) - 1);
    if (n <= 0) return;
    req[n] = 0;
    char method[16], path[2048];
    if (sscanf(req, "%15s %2047s", method, path) != 2) return;
    int is_post = !strcmp(method, "POST");
    if (!is_post && strcmp(method, "GET")) {
        hdr(c, "405 Method Not Allowed", "text/plain", 10);
        write(c, "read only\n", 10);
        return;
    }
    char *rng = strstr(req, "\r\nRange: ");
    if (rng) rng += 9;
    char *q = strchr(path, '?');
    char query[512] = {0};
    if (q) { strncpy(query, q + 1, sizeof(query) - 1); *q = 0; }

    if (is_post) {
        if (strcmp(path, "/del")) {
            hdr(c, "404 Not Found", "text/plain", 9);
            write(c, "not found", 9);
            return;
        }
        char *body = strstr(req, "\r\n\r\n");
        body = body ? body + 4 : (char *)"";
        char f[256] = {0}, t[8] = {0};
        char *pf = strstr(body, "f="), *pt = strstr(body, "t=");
        if (pf) sscanf(pf + 2, "%255[^&\r\n]", f);
        if (pt) sscanf(pt + 2, "%7[^&\r\n]", t);
        if (f[0]) del_file(f, t[0] == 'v');
        redirect_home(c);
        return;
    }

    if (!strcmp(path, "/")) { gallery(c); return; }
    if (!strcmp(path, "/view")) {
        char *f = strstr(query, "f=");
        if (!f || !safe_name(f + 2)) { hdr(c, "400 Bad Request", "text/plain", 0); return; }
        viewpage(c, f + 2); return;
    }
    if (!strncmp(path, "/t/", 3) && safe_name(path + 3)) { thumb(c, path + 3); return; }
    if (!strncmp(path, "/p/", 3) && is_img(path + 3) && safe_name(path + 3)) {
        char p[512]; snprintf(p, sizeof(p), PHOTOS "/%s", path + 3);
        send_file(c, p, ctype(path + 3), 0, NULL); return;
    }
    if (!strncmp(path, "/d/", 3) && safe_name(path + 3)) {
        char p[512];
        if (is_img(path + 3)) snprintf(p, sizeof(p), PHOTOS "/%s", path + 3);
        else if (is_vid(path + 3)) snprintf(p, sizeof(p), VIDEOS "/%s", path + 3);
        else { hdr(c, "404 Not Found", "text/plain", 9); write(c, "not found", 9); return; }
        send_file(c, p, ctype(path + 3), 1, NULL); return;
    }
    if (!strncmp(path, "/v/", 3) && is_vid(path + 3) && safe_name(path + 3)) {
        char p[512]; snprintf(p, sizeof(p), VIDEOS "/%s", path + 3);
        send_file(c, p, "video/mp4", 0, rng); return;
    }
    hdr(c, "404 Not Found", "text/plain", 9);
    write(c, "not found", 9);
}
int main(int argc, char **argv) {
    int port = argc > 1 ? atoi(argv[1]) : 8080;
    signal(SIGCHLD, SIG_IGN);
    signal(SIGPIPE, SIG_IGN);
    int s = socket(AF_INET, SOCK_STREAM, 0);
    int one = 1;
    setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
    struct sockaddr_in a = {0};
    a.sin_family = AF_INET; a.sin_port = htons(port); a.sin_addr.s_addr = INADDR_ANY;
    if (bind(s, (struct sockaddr *)&a, sizeof(a))) { perror("bind"); return 1; }
    listen(s, 32);
    fprintf(stderr, "album listening on %d\n", port);
    for (;;) {
        int c = accept(s, NULL, NULL);
        if (c < 0) continue;
        if (fork() == 0) { close(s); handle(c); close(c); _exit(0); }
        close(c);
    }
}

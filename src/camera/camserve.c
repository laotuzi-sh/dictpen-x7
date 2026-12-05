// camserve.c - 极简 HTTP 文件服务, 用于导出 /userdisk/photos 与 /userdisk/videos
// 功能: 分组列表(同名 jpg/raw/json 合并)、缩略图、页内预览、整组删除
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <ctype.h>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <signal.h>
#include <errno.h>
#include <sys/stat.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <netinet/in.h>
#include <arpa/inet.h>

#define MAXREQ 16384
#define MAXGROUPS 400

typedef struct {
    char base[192];
    char jpg[224];
    char raw[224];
    char dng[224];
    char json[224];
    char mp4[224];
    long js, rs, ds, jss, ms;
} Group;

static Group g_groups[MAXGROUPS];

static void send_all(int fd, const void *buf, size_t n) {
    const char *p = (const char *)buf;
    while (n > 0) {
        ssize_t w = write(fd, p, n);
        if (w <= 0) {
            if (errno == EINTR) continue;
            break;
        }
        p += w;
        n -= (size_t)w;
    }
}

static void send_str(int fd, const char *s) { send_all(fd, s, strlen(s)); }

static void send_simple(int cfd, const char *status) {
    char buf[256];
    int n = snprintf(buf, sizeof(buf),
        "HTTP/1.1 %s\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", status);
    if (n > 0) send_all(cfd, buf, (size_t)n);
}

static void send_json(int cfd, int code, const char *json) {
    char hdr[256];
    int n = snprintf(hdr, sizeof(hdr),
        "HTTP/1.1 %d %s\r\nContent-Type: application/json\r\nContent-Length: %zu\r\n"
        "Connection: close\r\n\r\n",
        code, code == 200 ? "OK" : (code == 400 ? "Bad Request" :
              (code == 404 ? "Not Found" : "Internal Server Error")),
        strlen(json));
    if (n > 0) send_all(cfd, hdr, (size_t)n);
    send_str(cfd, json);
}

static const char *mime_of(const char *name) {
    const char *d = strrchr(name, '.');
    if (!d) return "application/octet-stream";
    if (!strcasecmp(d, ".jpg") || !strcasecmp(d, ".jpeg")) return "image/jpeg";
    if (!strcasecmp(d, ".mp4")) return "video/mp4";
    if (!strcasecmp(d, ".h264")) return "video/h264";
    if (!strcasecmp(d, ".png")) return "image/png";
    if (!strcasecmp(d, ".json")) return "application/json";
    if (!strcasecmp(d, ".raw") || !strcasecmp(d, ".dng")) return "application/octet-stream";
    return "application/octet-stream";
}

static int is_media(const char *n) {
    const char *d = strrchr(n, '.');
    if (!d) return 0;
    return !strcasecmp(d, ".jpg") || !strcasecmp(d, ".jpeg") ||
           !strcasecmp(d, ".mp4") || !strcasecmp(d, ".h264") ||
           !strcasecmp(d, ".raw") || !strcasecmp(d, ".dng") || !strcasecmp(d, ".json");
}

static int cmp_desc(const struct dirent **a, const struct dirent **b) {
    return strcmp((*b)->d_name, (*a)->d_name);
}

static void esc_html(const char *s, char *out, size_t n) {
    size_t o = 0;
    for (; *s && o + 7 < n; s++) {
        if (*s == '&') { memcpy(out + o, "&amp;", 5); o += 5; }
        else if (*s == '<') { memcpy(out + o, "&lt;", 4); o += 4; }
        else if (*s == '>') { memcpy(out + o, "&gt;", 4); o += 4; }
        else if (*s == '"') { memcpy(out + o, "&quot;", 6); o += 6; }
        else if (*s == '\'') { memcpy(out + o, "&#39;", 5); o += 5; }
        else out[o++] = *s;
    }
    out[o] = 0;
}

static void fmt_size(long b, char *out, size_t n) {
    if (b >= 1048576) snprintf(out, n, "%.1f MB", b / 1048576.0);
    else if (b >= 1024) snprintf(out, n, "%ld KB", b / 1024);
    else snprintf(out, n, "%ld B", b);
}

static Group *group_for(const char *name) {
    const char *d = strrchr(name, '.');
    size_t bl = d ? (size_t)(d - name) : strlen(name);
    if (bl == 0 || bl >= sizeof(g_groups[0].base)) return NULL;
    for (int i = 0; i < MAXGROUPS; i++) {
        if (!g_groups[i].base[0]) break;
        if (strlen(g_groups[i].base) == bl && !strncmp(g_groups[i].base, name, bl))
            return &g_groups[i];
    }
    for (int i = 0; i < MAXGROUPS; i++) {
        if (!g_groups[i].base[0]) {
            memset(&g_groups[i], 0, sizeof(Group));
            memcpy(g_groups[i].base, name, bl);
            g_groups[i].base[bl] = 0;
            return &g_groups[i];
        }
    }
    return NULL;
}

static void group_add(Group *g, const char *name, long sz) {
    const char *d = strrchr(name, '.');
    if (!d) return;
    if (!strcasecmp(d, ".jpg") || !strcasecmp(d, ".jpeg")) {
        snprintf(g->jpg, sizeof(g->jpg), "%s", name); g->js = sz;
    } else if (!strcasecmp(d, ".raw")) {
        snprintf(g->raw, sizeof(g->raw), "%s", name); g->rs = sz;
    } else if (!strcasecmp(d, ".dng")) {
        snprintf(g->dng, sizeof(g->dng), "%s", name); g->ds = sz;
    } else if (!strcasecmp(d, ".json")) {
        snprintf(g->json, sizeof(g->json), "%s", name); g->jss = sz;
    } else if (!strcasecmp(d, ".mp4") || !strcasecmp(d, ".h264")) {
        snprintf(g->mp4, sizeof(g->mp4), "%s", name); g->ms = sz;
    }
}

static void render_group(int cfd, const char *url, Group *g) {
    char line[2048], nm[512], sz[32];
    int is_video = !strcmp(url, "videos");

    send_str(cfd, "<div class=group>");

    if (g->jpg[0]) {
        snprintf(line, sizeof(line),
            "<img class=thumb loading=lazy alt=\"\" src=\"/%s/%s\" onclick=\"showImg('/%s/%s')\">",
            url, g->jpg, url, g->jpg);
        send_str(cfd, line);
    } else if (g->mp4[0] && is_video) {
        snprintf(line, sizeof(line),
            "<div class=thumb onclick=\"showVid('/%s/%s')\">"
            "<svg viewBox=\"0 0 24 24\" width=\"26\" height=\"26\" fill=\"#8ab4f8\">"
            "<path d=\"M8 5v14l11-7z\"/></svg></div>", url, g->mp4);
        send_str(cfd, line);
    } else if (g->mp4[0]) {
        snprintf(line, sizeof(line),
            "<div class=thumb onclick=\"showVid('/%s/%s')\">"
            "<svg viewBox=\"0 0 24 24\" width=\"26\" height=\"26\" fill=\"#8ab4f8\">"
            "<path d=\"M8 5v14l11-7z\"/></svg></div>", url, g->mp4);
        send_str(cfd, line);
    } else {
        send_str(cfd, "<div class=thumb>DNG</div>");
    }

    esc_html(g->base, nm, sizeof(nm));
    snprintf(line, sizeof(line), "<div class=info><div class=name>%s</div><div class=meta>", nm);
    send_str(cfd, line);

    if (g->jpg[0]) {
        fmt_size(g->js, sz, sizeof(sz));
        snprintf(line, sizeof(line),
            "<a href=\"/%s/%s\" download>JPG %s</a>", url, g->jpg, sz);
        send_str(cfd, line);
    }
    if (g->mp4[0]) {
        fmt_size(g->ms, sz, sizeof(sz));
        snprintf(line, sizeof(line),
            "<a href=\"/%s/%s\" download>MP4 %s</a>", url, g->mp4, sz);
        send_str(cfd, line);
    }
    if (g->dng[0]) {
        fmt_size(g->ds, sz, sizeof(sz));
        snprintf(line, sizeof(line),
            "<a href=\"/%s/%s\" download>DNG %s</a>", url, g->dng, sz);
        send_str(cfd, line);
    }
    if (g->json[0]) {
        fmt_size(g->jss, sz, sizeof(sz));
        snprintf(line, sizeof(line),
            "<a href=\"/%s/%s\" download>JSON %s</a>", url, g->json, sz);
        send_str(cfd, line);
    }

    snprintf(line, sizeof(line),
        "</div></div><button class=del onclick=\"delGroup('%s','%s')\">删除</button></div>",
        url, g->base);
    send_str(cfd, line);
}

static void list_dir(int cfd, const char *dir, const char *url) {
    struct dirent **list = NULL;
    int n = scandir(dir, &list, NULL, cmp_desc);
    if (n < 0) return;

    memset(g_groups, 0, sizeof(g_groups));
    for (int i = 0; i < n; i++) {
        if (!is_media(list[i]->d_name)) { free(list[i]); continue; }
        char path[512];
        snprintf(path, sizeof(path), "%s/%s", dir, list[i]->d_name);
        struct stat st;
        if (stat(path, &st) == 0) {
            Group *g = group_for(list[i]->d_name);
            if (g) group_add(g, list[i]->d_name, (long)st.st_size);
        }
        free(list[i]);
    }
    free(list);

    for (int i = 0; i < MAXGROUPS && g_groups[i].base[0]; i++)
        render_group(cfd, url, &g_groups[i]);
}

static const char *INDEX_HEAD =
    "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n"
    "Cache-Control: no-store\r\nPragma: no-cache\r\nConnection: close\r\n\r\n"
    "<!doctype html><html><head><meta charset=utf-8>"
    "<meta name=viewport content=\"width=device-width,initial-scale=1\">"
    "<title>词典笔相册</title><style>"
    "body{background:#121417;color:#e8ecf1;font-family:system-ui,sans-serif;margin:0;padding:16px}"
    "h1{font-size:20px;margin:0 0 4px}"
    "h2{font-size:15px;color:#9aa4ae;margin:22px 0 8px}"
    ".tip{color:#6b7480;font-size:12px;margin:2px 0 6px}"
    ".group{display:flex;align-items:center;gap:10px;padding:8px 4px;border-bottom:1px solid #23282e}"
    ".thumb{width:64px;height:64px;border-radius:6px;background:#1c2126;object-fit:cover;"
    "flex:0 0 64px;display:flex;align-items:center;justify-content:center;color:#6b7480;"
    "font-size:12px;cursor:zoom-in;overflow:hidden}"
    ".info{flex:1;min-width:0}"
    ".name{font-size:14px;word-break:break-all}"
    ".meta{font-size:12px;color:#6b7480;margin-top:5px}"
    ".meta a{color:#4da3ff;text-decoration:none;margin-right:10px;white-space:nowrap}"
    ".del{background:#2a1c1f;color:#ff6b6b;border:1px solid #4a2a2f;border-radius:6px;"
    "padding:7px 10px;font-size:12px;cursor:pointer;flex:0 0 auto}"
    ".del:active{background:#3a2226}"
    "#modal{position:fixed;inset:0;background:rgba(0,0,0,.88);display:none;align-items:center;"
    "justify-content:center;padding:16px;z-index:9}"
    "#modal.on{display:flex}"
    "#mbody{display:flex;flex-direction:column;align-items:center}"
    "#mbody img,#mbody video{max-width:92vw;max-height:88vh;border-radius:4px}"
    ".vfallback{color:#9aa4ae;font-size:12px;margin-top:8px}"
    ".vfallback a{color:#4da3ff}"
    ".verr{color:#ff9b9b;font-size:14px;text-align:center;padding:24px}"
    ".verr a{color:#4da3ff}"
    "#mc{position:absolute;top:8px;right:18px;font-size:30px;color:#fff;cursor:pointer;line-height:1}"
    "</style></head><body><h1>词典笔相册</h1>"
    "<div class=tip>页面版本 2026-11-29a · 点击缩略图预览；删除键会删除同名的 jpg/raw/json 整组文件。</div>";

static void index_page(int cfd) {
    send_str(cfd, INDEX_HEAD);
    send_str(cfd, "<h2>照片</h2>");
    list_dir(cfd, "/userdisk/photos", "photos");
    send_str(cfd, "<h2>视频</h2>");
    list_dir(cfd, "/userdisk/videos", "videos");
    send_str(cfd,
        "<div id=modal onclick=\"if(event.target===this)closeM()\">"
        "<span id=mc onclick=\"closeM()\">&times;</span><div id=mbody></div></div>"
        "<script>"
        "function showImg(u){document.getElementById('mbody').innerHTML='<img src=\"'+u+'\">';"
        "document.getElementById('modal').classList.add('on')}"
        "function showVid(u){var m=document.getElementById('mbody');"
        "m.innerHTML='<video src=\"'+u+'\" controls autoplay muted playsinline preload=\"auto\"></video>"
        "<div class=\"vfallback\">若黑屏或无法播放，<a href=\"'+u+'\" download>点此下载原文件</a></div>';"
        "var v=m.querySelector('video');"
        "if(v){v.onerror=function(){m.innerHTML='<div class=\"verr\">该视频无法播放（错误码 '"
        "+(v.error?v.error.code:'?')+'），<a href=\"'+u+'\" download>点此下载</a></div>'};"
        "var p=v.play();if(p&&p.catch)p.catch(function(){})}"
        "document.getElementById('modal').classList.add('on')}"
        "function closeM(){document.getElementById('mbody').innerHTML='';"
        "document.getElementById('modal').classList.remove('on')}"
        "document.addEventListener('keydown',function(e){if(e.key==='Escape')closeM()});"
        "function delGroup(d,b){"
        "if(!confirm('删除整组 '+b+' ？\\n同名的 jpg/raw/json 会一起删除，不可恢复。'))return;"
        "fetch('/delete',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},"
        "body:'dir='+d+'&base='+encodeURIComponent(b)})"
        ".then(function(r){return r.json()})"
        ".then(function(j){if(j.ok)location.reload();else alert('删除失败: '+(j.error||'unknown'))})"
        ".catch(function(e){alert('删除失败: '+e)})}"
        "</script></body></html>");
}

static void serve_file(int cfd, const char *path, const char *range) {
    struct stat st;
    if (stat(path, &st) < 0 || !S_ISREG(st.st_mode)) {
        send_simple(cfd, "404 Not Found");
        return;
    }
    long start = 0, end = (long)st.st_size - 1;
    int partial = 0;
    if (range && !strncasecmp(range, "bytes=", 6)) {
        long s = -1, e = -1;
        int nf = sscanf(range + 6, "%ld-%ld", &s, &e);
        int bad = 0;
        if (nf == 2 && s >= 0) {
            // 显式区间 bytes=s-e，注意 e==0 是合法值
            if (e > end) e = end;
            if (e < s) bad = 1;
            else { start = s; end = e; partial = 1; }
        } else if (nf == 1 && s < 0) {
            // 后缀区间 bytes=-N
            long n = -s;
            if (n <= 0) bad = 1;
            else {
                start = (n >= st.st_size) ? 0 : (long)st.st_size - n;
                end = (long)st.st_size - 1;
                partial = 1;
            }
        } else if (nf == 1 && s >= 0) {
            // 开放区间 bytes=s-
            if (s > end) bad = 1;
            else { start = s; partial = 1; }
        } else {
            bad = 1;
        }
        if (bad || start > end || start >= st.st_size) {
            send_all(cfd, "HTTP/1.1 416 Range Not Satisfiable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", strlen("HTTP/1.1 416 Range Not Satisfiable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"));
            return;
        }
    }
    int fd = open(path, O_RDONLY);
    if (fd < 0) {
        send_all(cfd, "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", strlen("HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"));
        return;
    }
    char hdr[512];
    int hl;
    if (partial) {
        hl = snprintf(hdr, sizeof(hdr),
            "HTTP/1.1 206 Partial Content\r\nContent-Type: %s\r\nContent-Length: %ld\r\n"
            "Content-Range: bytes %ld-%ld/%ld\r\nAccept-Ranges: bytes\r\nConnection: close\r\n\r\n",
            mime_of(path), end - start + 1, start, end, (long)st.st_size);
    } else {
        hl = snprintf(hdr, sizeof(hdr),
            "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %ld\r\n"
            "Accept-Ranges: bytes\r\nConnection: close\r\n\r\n",
            mime_of(path), (long)st.st_size);
    }
    send_all(cfd, hdr, (size_t)hl);
    if (lseek(fd, start, SEEK_SET) >= 0) {
        char buf[65536];
        long remain = end - start + 1;
        while (remain > 0) {
            size_t want = remain > (long)sizeof(buf) ? sizeof(buf) : (size_t)remain;
            ssize_t r = read(fd, buf, want);
            if (r <= 0) break;
            send_all(cfd, buf, (size_t)r);
            remain -= r;
        }
    }
    close(fd);
}

static char *find_ci(char *hay, const char *needle) {
    size_t nl = strlen(needle);
    for (char *p = hay; *p; p++)
        if (!strncasecmp(p, needle, nl)) return p;
    return NULL;
}

static int url_decode(const char *s, char *out, size_t n) {
    size_t o = 0;
    while (*s && o + 1 < n) {
        if (*s == '%' && isxdigit((unsigned char)s[1]) && isxdigit((unsigned char)s[2])) {
            char hex[3] = { s[1], s[2], 0 };
            out[o++] = (char)strtol(hex, NULL, 16);
            s += 3;
        } else if (*s == '+') {
            out[o++] = ' ';
            s++;
        } else {
            out[o++] = *s++;
        }
    }
    out[o] = 0;
    return (int)o;
}

// 返回删除的文件数, -1 表示目录打不开
static int delete_group(const char *dirpath, const char *base) {
    struct dirent **list = NULL;
    int n = scandir(dirpath, &list, NULL, alphasort);
    if (n < 0) return -1;
    int cnt = 0;
    size_t bl = strlen(base);
    for (int i = 0; i < n; i++) {
        const char *nm = list[i]->d_name;
        const char *d = strrchr(nm, '.');
        size_t nl = d ? (size_t)(d - nm) : strlen(nm);
        if (nl == bl && !strncmp(nm, base, bl)) {
            char path[512];
            snprintf(path, sizeof(path), "%s/%s", dirpath, nm);
            if (unlink(path) == 0) cnt++;
        }
        free(list[i]);
    }
    free(list);
    return cnt;
}

static void handle_delete(int cfd, const char *body, size_t blen) {
    char dir[16] = {0}, base[192] = {0};
    const char *p = body, *end = body + blen;
    while (p < end) {
        const char *amp = memchr(p, '&', (size_t)(end - p));
        size_t seg = amp ? (size_t)(amp - p) : (size_t)(end - p);
        char tmp[512];
        if (seg < sizeof(tmp)) {
            memcpy(tmp, p, seg);
            tmp[seg] = 0;
            char *eq = strchr(tmp, '=');
            if (eq) {
                *eq = 0;
                char val[192];
                url_decode(eq + 1, val, sizeof(val));
                if (!strcmp(tmp, "dir")) snprintf(dir, sizeof(dir), "%s", val);
                else if (!strcmp(tmp, "base")) snprintf(base, sizeof(base), "%s", val);
            }
        }
        p = amp ? amp + 1 : end;
    }
    const char *dirpath = NULL;
    if (!strcmp(dir, "photos")) dirpath = "/userdisk/photos";
    else if (!strcmp(dir, "videos")) dirpath = "/userdisk/videos";
    if (!dirpath || !base[0] || strchr(base, '/') || strchr(base, '\\') || strstr(base, "..")) {
        send_json(cfd, 400, "{\"ok\":false,\"error\":\"bad request\"}");
        return;
    }
    int cnt = delete_group(dirpath, base);
    if (cnt < 0) {
        send_json(cfd, 500, "{\"ok\":false,\"error\":\"scandir failed\"}");
        return;
    }
    char json[128];
    snprintf(json, sizeof(json), "{\"ok\":true,\"deleted\":%d}", cnt);
    send_json(cfd, 200, json);
}

static void handle(int cfd) {
    char req[MAXREQ];
    size_t used = 0;
    char *hdr_end = NULL;
    req[0] = 0;
    while (used < sizeof(req) - 1) {
        ssize_t n = read(cfd, req + used, sizeof(req) - 1 - used);
        if (n <= 0) break;
        used += (size_t)n;
        req[used] = 0;
        hdr_end = strstr(req, "\r\n\r\n");
        if (hdr_end) break;
    }
    if (used == 0) return;

    char *body = NULL;
    size_t body_len = 0;
    if (hdr_end) {
        body = hdr_end + 4;
        body_len = used - (size_t)(body - req);
        char *clp = find_ci(req, "content-length:");
        if (clp && clp < hdr_end) {
            size_t cl = (size_t)strtoul(clp + 15, NULL, 10);
            while (body_len < cl && used < sizeof(req) - 1) {
                ssize_t n = read(cfd, req + used, sizeof(req) - 1 - used);
                if (n <= 0) break;
                used += (size_t)n;
                req[used] = 0;
                body_len = used - (size_t)(body - req);
            }
            if (body_len > cl) body_len = cl;
        }
    }

    char method[16], url[1024];
    method[0] = url[0] = 0;
    if (sscanf(req, "%15s %1023s", method, url) != 2) return;

    char *range = strstr(req, "Range: ");
    if (!range) range = strstr(req, "range: ");
    if (range) {
        range += 7;
        char *e = strstr(range, "\r\n");
        if (e) *e = 0;
    }
    int head_only = !strcmp(method, "HEAD");
    int is_post = !strcmp(method, "POST");
    if (strcmp(method, "GET") && !head_only && !is_post) {
        send_all(cfd, "HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", strlen("HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"));
        return;
    }
    if (is_post) {
        if (!strcmp(url, "/delete") && body) handle_delete(cfd, body, body_len);
        else send_json(cfd, 404, "{\"ok\":false,\"error\":\"not found\"}");
        return;
    }
    if (!strcmp(url, "/")) {
        if (head_only) {
            // HEAD 只发头部, 不发 HTML body
            const char *he = strstr(INDEX_HEAD, "\r\n\r\n");
            size_t hl = he ? (size_t)(he + 4 - INDEX_HEAD) : strlen(INDEX_HEAD);
            send_all(cfd, INDEX_HEAD, hl);
            return;
        }
        index_page(cfd);
        return;
    }

    const char *dir = NULL;
    if (!strncmp(url, "/photos/", 8)) dir = "/userdisk/photos";
    else if (!strncmp(url, "/videos/", 8)) dir = "/userdisk/videos";
    else {
        send_simple(cfd, "404 Not Found");
        return;
    }
    // 先按 '?' 截断查询串, 再百分号解码; 之后校验目录穿越
    char rawname[512], name[512];
    const char *u = url + 8;
    size_t ul = strcspn(u, "?");
    if (ul >= sizeof(rawname)) ul = sizeof(rawname) - 1;
    memcpy(rawname, u, ul);
    rawname[ul] = 0;
    url_decode(rawname, name, sizeof(name));
    if (strstr(name, "..") || strchr(name, '/') || strchr(name, '\\')) {
        send_all(cfd, "HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", strlen("HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"));
        return;
    }
    char path[512];
    snprintf(path, sizeof(path), "%s/%s", dir, name);
    if (head_only) {
        struct stat st;
        if (stat(path, &st) < 0) {
            send_simple(cfd, "404 Not Found");
            return;
        }
        char hdr[256];
        int hl = snprintf(hdr, sizeof(hdr),
            "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %ld\r\nConnection: close\r\n\r\n",
            mime_of(path), (long)st.st_size);
        send_all(cfd, hdr, (size_t)hl);
        return;
    }
    serve_file(cfd, path, range);
}

int main(int argc, char **argv) {
    int port = argc > 1 ? atoi(argv[1]) : 8080;
    signal(SIGPIPE, SIG_IGN);
    signal(SIGCHLD, SIG_IGN);

    int sfd = socket(AF_INET, SOCK_STREAM, 0);
    if (sfd < 0) { perror("socket"); return 1; }
    int one = 1;
    setsockopt(sfd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_ANY);
    addr.sin_port = htons((uint16_t)port);
    if (bind(sfd, (struct sockaddr *)&addr, sizeof(addr)) < 0) { perror("bind"); return 1; }
    if (listen(sfd, 16) < 0) { perror("listen"); return 1; }
    printf("camserve listening :%d\n", port);
    fflush(stdout);

    for (;;) {
        int cfd = accept(sfd, NULL, NULL);
        if (cfd < 0) {
            if (errno == EINTR) continue;
            break;
        }
        pid_t pid = fork();
        if (pid == 0) {
            close(sfd);
            handle(cfd);
            close(cfd);
            _exit(0);
        }
        close(cfd);
    }
    return 0;
}

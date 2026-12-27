// apicheck <api.txt> <result.txt>: asks the system it runs on for every name of tools/apilist.py's list. Each line of the list is written
// again with an answer after it: yes, no, or unknown (a member of a protocol that nothing here uses). It only asks the system's loader and
// the Objective-C runtime, so it says that a name is there, not that it works. Runs in Anyon and on a Mac:
//   clang -fobjc-arc -framework Foundation -o apicheck apicheck.m && ./apicheck api.txt result.txt
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <fts.h>
#include <stdio.h>
#include <string.h>

static NSMutableSet *implemented; // selectors that any class has

static void remember(Class class) {
    unsigned count = 0;
    Method *methods = class_copyMethodList(class, &count);
    for (unsigned i = 0; i < count; i++)
        [implemented addObject: [NSValue valueWithPointer: method_getName(methods[i])]];
    free(methods);
}

static void loadFrameworks(void) {
    char *folders[] = { "/System/Library/Frameworks", NULL };
    FTS *tree = fts_open(folders, FTS_PHYSICAL | FTS_NOCHDIR, NULL);
    const char *skip = getenv("APICHECK_SKIP");
    int loaded = 0;
    for (FTSENT *entry; (entry = fts_read(tree));) {
        const char *dot = strrchr(entry->fts_name, '.');
        if (entry->fts_info != FTS_D || !dot || strcmp(dot, ".framework") != 0) {
            // only umbrella frameworks have others inside
            if (entry->fts_info == FTS_D && entry->fts_level > 0 && strcmp(entry->fts_name, "Versions") != 0 &&
                strcmp(entry->fts_name, "Frameworks") != 0 && !(entry->fts_level > 1 && strlen(entry->fts_name) == 1))
                fts_set(tree, entry, FTS_SKIP);
            continue;
        }
        char name[256], path[2048];
        snprintf(name, sizeof name, "%.*s", (int) (dot - entry->fts_name), entry->fts_name);
        snprintf(path, sizeof path, "%s/%s", entry->fts_path, name);
        if (skip && strstr(skip, name))
            continue;
        fprintf(stderr, "loading %s\n", path);
        if (dlopen(path, RTLD_LAZY | RTLD_GLOBAL))
            loaded++;
        else
            fprintf(stderr, "not loaded: %s\n", dlerror());
    }
    fts_close(tree);
    fprintf(stderr, "%d frameworks loaded\n", loaded);
}

static const char *member(BOOL inProtocol, const char *owner, const char *name, BOOL property) {
    BOOL ofClass = name[0] == '+';
    if (name[0] == '+' || name[0] == '-')
        name += strspn(name, "+- ");
    char is[512];
    snprintf(is, sizeof is, "is%c%s", name[0] >= 'a' && name[0] <= 'z' ? name[0] - 32 : name[0], name[0] ? name + 1 : "");
    SEL selectors[] = { sel_registerName(name), sel_registerName(is) };
    if (inProtocol) {
        Protocol *protocol = objc_getProtocol(owner);
        for (int i = 0; i <= property; i++) {
            if ([implemented containsObject: [NSValue valueWithPointer: selectors[i]]])
                return "yes";
            for (int kind = 0; protocol && kind < 4; kind++)
                if (protocol_getMethodDescription(protocol, selectors[i], kind & 1, kind & 2).name)
                    return "yes";
        }
        return protocol ? "no" : "unknown";
    }
    Class class = objc_getClass(owner);
    if (!class)
        return "no";
    if (property && class_getProperty(class, name))
        return "yes";
    for (int i = 0; i <= property; i++)
        if (((property || !ofClass) && class_getInstanceMethod(class, selectors[i])) ||
            ((property || ofClass) && class_getClassMethod(class, selectors[i])))
            return "yes";
    return "no";
}

int main(int argc, char **argv) {
    if (argc < 3)
        return fprintf(stderr, "apicheck <api.txt> <result.txt>\n"), 2;
    @autoreleasepool {
        loadFrameworks();
        implemented = [NSMutableSet set];
        unsigned count = 0;
        Class *classes = objc_copyClassList(&count);
        for (unsigned i = 0; i < count; i++) {
            remember(classes[i]);
            remember(object_getClass((id) classes[i]));
        }
        FILE *in = fopen(argv[1], "r"), *out = fopen(argv[2], "w");
        if (!in || !out)
            return perror("apicheck"), 2;
        NSOperatingSystemVersion version = [[NSProcessInfo processInfo] operatingSystemVersion];
        fprintf(out, "# macOS %ld.%ld.%ld\n", (long) version.majorVersion, (long) version.minorVersion, (long) version.patchVersion);
        char line[4096], fields[4096];
        while (fgets(line, sizeof line, in)) {
            line[strcspn(line, "\n")] = 0;
            strcpy(fields, line);
            char *rest = fields, *part[4];
            for (int i = 0; i < 4; i++)
                part[i] = strsep(&rest, "\t") ?: "";
            const char *kind = part[1], *name = part[3], *owner = strchr(part[2], ':');
            const char *answer = "no";
            if (!strcmp(kind, "class"))
                answer = objc_getClass(name) ? "yes" : "no";
            else if (!strcmp(kind, "protocol"))
                answer = objc_getProtocol(name) ? "yes" : "unknown"; // only there when some code refers to it
            else if (!strcmp(kind, "method") || !strcmp(kind, "property"))
                answer = member(!strncmp(part[2], "protocol", 8), owner ? owner + 1 : "", name, kind[0] == 'p');
            else
                answer = dlsym(RTLD_DEFAULT, name) ? "yes" : "no";
            fprintf(out, "%s\t%s\n", line, answer);
        }
        fclose(out);
    }
    return 0;
}

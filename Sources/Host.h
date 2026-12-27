#include <util.h>
#include <sqlite3.h>
#include <stdint.h>
typedef struct {
    int pid, parent, kind, port, clients, viaDev, dockerVM, measured;
    uint64_t born, bytes, ns;
    char ident[64], name[64], cwd[1024];
} ACRow;
typedef struct {
    uint64_t used, total, swap, active, idle, compressed;
    int pressure;
} ACGauge;
ACGauge ac_gauge(void);
int ac_rows(ACRow *rows, int limit);
int ac_verify(int pid, uint64_t born, int port, int allowClients);
int ac_verify_group(int pid, uint64_t born, int port, const char *cwd);
int ac_stop(int pid, uint64_t born, int port);

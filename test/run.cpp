// Runs one of the tests here with Luau alone, without the goggles or the checker:
//   run <the mod's folder> test/raid_test.luau [words the test reads as args]
// Build it with Luau's sources (fpvOS_modkit has them in third_party/luau).
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <sstream>
#include <string>

#include "lua.h"
#include "luacode.h"
#include "lualib.h"

static std::string dir;
static std::map<std::string, int> had;

static void load(lua_State* L, const std::string& path, int results) {
    std::ifstream f(dir + "/" + path);
    std::stringstream s;
    s << f.rdbuf();
    const std::string text = s.str();
    size_t n = 0;
    lua_CompileOptions o = {};
    o.optimizationLevel = 2;
    o.debugLevel = 1;
    o.vectorLib = "vector";
    o.vectorCtor = "create";
    char* code = luau_compile(text.data(), text.size(), &o, &n);
    const int bad = luau_load(L, ("=" + path).c_str(), code, n, 0);
    std::free(code);
    if (bad || lua_pcall(L, 0, results, 0)) { std::printf("%s\n", lua_tostring(L, -1)); std::exit(1); }
}
static int require(lua_State* L) {
    const std::string name = luaL_checkstring(L, 1);
    if (!had.count(name)) { load(L, name + ".luau", 1); had[name] = lua_ref(L, -1); lua_pop(L, 1); }
    lua_getref(L, had[name]);
    return 1;
}
static int clock(lua_State* L) {
    lua_pushnumber(L, std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count());
    return 1;
}
int main(int argc, char** argv) {
    if (argc < 3) return 2;
    dir = argv[1];
    lua_State* L = luaL_newstate();
    luaL_openlibs(L);
    lua_pushcfunction(L, require, "require");
    lua_setglobal(L, "require");
    lua_pushcfunction(L, clock, "clock");
    lua_setglobal(L, "clock");
    lua_newtable(L);
    for (int i = 3; i < argc; i++) { lua_pushstring(L, argv[i]); lua_rawseti(L, -2, i - 2); }
    lua_setglobal(L, "args");
    load(L, argv[2], 1);
    return lua_toboolean(L, -1) ? 0 : 1;
}

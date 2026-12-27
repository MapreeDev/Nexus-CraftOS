-- for tests that load src modules without test/sim.lua: where Nexus is and the language of the checks
NEXUS_DIR = "src/nexus"
settings = settings or {get = function(name, default) if name == "nexus.lang" then return "pt" end return default end}

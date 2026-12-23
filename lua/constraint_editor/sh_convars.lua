CreateConVar(
	"sv_constraint_editor_max_edit",
	game.SinglePlayer() and "8192" or "32",
	{ FCVAR_REPLICATED },
	"The maximum amount of constraints that can be modified at once using constraint editor.",
	-- In the worst possible case, sending 21842 constraint IDs (and nothing else) can overflow the net buffer.
	-- This never happens as there's a max of around 8000 entities.
	1, 8192
)

-- CreateConVar(
-- 	"sv_constraint_editor_allow_ent_change",
-- 	"1",
-- 	{ FCVAR_REPLICATED },
-- 	"Allow changing the entities constraints are linked to using constraint editor.",
-- 	0, 1
-- )


CreateConVar(
	"sv_constraint_editor_max_duplicate",
	game.SinglePlayer() and "4" or "1",
	{ FCVAR_REPLICATED },
	"The maximum amount of constraints that can be duplicated at once using constraint editor.",
	0, 4096
)
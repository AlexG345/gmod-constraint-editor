-- Finds all constraints (optionally of a certain type) linked to some specific entities
--
-- Arguments:
--	entities (table): table whose values should be the entities to which the constraints have to be linked to
--	consrType (string): the type of constraint to be matched (Rope, Weld, ...), use nil or false for no type restriction
--
-- Returns:
--	constrs (table): sequential table whose values are the constraint entities that are linked to at least one entity from entities (arg), and optionally whose type is constrType (arg).
function ConstraintEditor.FindConstrsLinkedToEnts( entities, constrType )

	local constrs, found = {}, {}

	for _, ent in pairs( entities or {} ) do
		for _, constr in pairs( ent.Constraints ) do
			if constr and not found[constr] and ( not constrType or constr.Type == constrType ) then
				constrs[#constrs + 1]	= constr
				found[constr]			= true
			end
		end
	end

	return constrs
end


-- Finds all constraints linked to a specific entity but not to other specific entities
function ConstraintEditor.FindConstrsNotLinkedToEnts( ent, filter )

	if not ( filter and next( filter ) ) then return ent.Constraints end

	local constrs = {}

	for _, constr in pairs( ent.Constraints ) do

		local ent1, ent2 = constr.Ent1, constr.Ent2 or constr.Ent4

		if ent1 == ent and ent2 == ent or not ( filter[ent1] or filter[ent2] ) then
			constrs[#constrs + 1] = constr
		end
	end

	return constrs
end
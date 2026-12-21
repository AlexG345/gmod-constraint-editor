---------------------------
--  Basis of the system  --
---------------------------


-- Find the duplicator descriptor and constraint type for the given argument
--
-- Argument:
--	v (string | table | Entity): A constraint type, or a constraint entity or table, whose descriptor we want to get
--
-- Returns:
--	desc (table | nil): The duplicator descriptor for the constraint type represented by v (arg). It's a table that contains:
--		Func: the function used by the duplicator to build that type of constraint,
--  	Args: sequential table of the names of the arguments for the function above
--	constrType (string | nil): The constraint type represented by v (arg).
function ConstraintEditor.GetConstrDescriptor( v )

	local constrType	= isstring( v ) and v or ( istable( v ) or isentity( v ) ) and v.Type
	local desc			= duplicator.ConstraintType[constrType]
	if desc then return desc, constrType end

end




------------------------------
--  Default Values Getters  --
------------------------------


-- Table of arbitrary default values for constraint factories arguments.
local constrArgsDefaults = {

	Ent1			= NULL,
	Ent2			= NULL,
	Ent4			= NULL,
	Bone1			= 0,
	Bone2			= 0,

	color			= color_white,
	material		= "cable/rope",
	width			= 0,

	deleteonbreak	= false,
	disableOnRemove	= true,
	toggle			= false,
	starton			= false,
	stretchonly		= false,
	rigid			= false,

	fixed			= 0,
	nocollide		= 0,
	onlyrotation	= 0,

	xmin			= -180,
	ymin			= -180,
	zmin			= -180,
	xmax			= 180,
	ymax			= 180,
	zmax			= 180,
	xfric			= 0,
	yfric			= 0,
	zfric			= 0,

	friction		= 0,
	forcelimit		= 0,
	torquelimit		= 0,

	key				= 0,
	fwd_bind		= 0,
	bwd_bind		= 0,
	numpadkey_fwd	= 0,
	numpadkey_bwd	= 0,

	direction		= 1,
	fwd_speed		= 0,
	bwd_speed		= 0,
	torque			= 0,
	forcetime		= 0,
	period			= 0,
	amplitude		= 0,

	constant		= 0,
	damping			= 0,
	rdamping		= 0,

	length			= 0,
	addlength		= 0,
	Length1			= 0,
	Length2			= 0,

	LocalAxis		= vector_origin,
	LPos			= vector_origin,
	LPos1			= vector_origin,
	LPos2			= vector_origin,
	WPos2			= vector_origin,
	WPos3			= vector_origin,
	LPos4			= vector_origin,
}

-- Table of arbitrary default values for constraint factories arguments, specific to some constraint types
-- (e.g. nocollide for Weld is a boolean, while for other constraint types it's an integer)
local specificConstrArgsDefaults = {
	Weld = {
		nocollide = false
	},
	WireHydraulic = {
		MyCrtl = -1
	}
}

-- Gets the default value for a constraint duplicator argument, optionally considering the constraint type (Rope, Weld, ...)
--
-- Arguments:
--	arg (string): name of the constraint duplicator argument (e.g. width, length, material...)
--	constrType (string | nil): optional constraint type
--
-- Returns:
--	value (int | boolean | string | Vector | Color | Entity (NULL) | nil): if found, the arbitrary default value for arg (arg), optionally considering constrType (arg)
function ConstraintEditor.GetConstrArgDefault( arg, constrType )

	local value

	if constrType then
		local t	= specificConstrArgsDefaults[constrType]
		value	= t and t[arg]

		if value == nil then value = constrArgsDefaults[arg] end
	else
		value = constrArgsDefaults[arg]
	end

	-- TODO: check why we copy color but not vector?
	if IsColor( value ) then value = value:Copy() end

	return value

end




-------------------------------
--  Constraint Data Getters  --
-------------------------------


-- Get the names of the arguments corresponding to entities
--
-- Argument:
--	constrLike (Entity | table): Constraint entity or constraint data that uses string keys
--
-- Returns:
--	(table): a table that contains:
--		the key of the first entity the constraint is linked to
--		the key of the second entity the constraint is linked to
function ConstraintEditor.GetConstrEntKeys( constrLike )
	return {
		constrLike.Ent1 and "Ent1" or nil,
		constrLike.Ent2 and "Ent2" or constrLike.Ent4 and "Ent4" or nil
	}
end


-- Get the names of the arguments corresponding to entities
--
-- Argument:
--	constrLike (Entity | table): Constraint entity or constraint data that uses string keys
--
-- Returns:
--	(table): a table that contains:
--		the key of the first bone index the constraint is linked to
--		the key of the second bone index the constraint is linked to
function ConstraintEditor.GetConstrBoneKeys( constrLike )
	return {
		constrLike.Bone and "Bone" or constrLike.Bone1 and "Bone1" or nil,
		constrLike.Bone2 and "Bone2" or constrLike.Bone4 and "Bone4" or nil
	}
end


-- Get the names of the arguments corresponding to local positions
--
-- Argument:
--	constrLike (Entity | table): Constraint entity or constraint data that uses string keys
--
-- Returns:
--	(table): a sequential table that contains:
--		a table containing the keys of the positions that are local to the first entity
--		a table containing the keys of the positions that are local to the second entity
function ConstraintEditor.GetConstrPosKeys( constrLike )
	return {
		{
			constrLike.LPos1 and "LPos1" or nil,
			constrLike.LocalAxis and "LocalAxis" or nil
		},
		{
			constrLike.LPos2 and "LPos2" or constrLike.LPos4 and "LPos4" or constrLike.LPos and "LPos" or nil
		}
	}
end
ConstraintEditor.netTags = {
	CLEAR_ENTITY_SELECTION	= 0,
	SELECT_ENTITY			= 1,
	TOGGLE_ENTITY			= 2,
	IGNORE_ENTITY			= 3,
	TOOLGUN_LEFT_CLICK		= 4,
	TOOLGUN_RIGHT_CLICK		= 5,
	TOOLGUN_RELOAD			= 6,
	UPDATE_CONSTRS			= 7,
	REMOVE_CONSTRS			= 8,
	DUPLIC_CONSTRS			= 9,
	UNREGISTER_ALL_CONSTRS	= 10,
	REGISTER_CONSTRS		= 11,
	FILL_CONSTR_EDITOR		= 12,
	CLEAR_EDITOR_DATA		= 13,
	SELECT_CONSTRS			= 14,
	UNREGISTER_CONSTRS		= 15,
	TRANSFER_CONSTRS		= 16,
	TRANSFER_ALL_CONSTRS	= 17,
}


-- Debug function to get the name of a net tag
--
-- Arguments:
--	netTag (number)
--
-- Returns:
--	(string): The key used to access netTag (arg) through ConstraintEditor.netTags
-- function getNetTagName( netTag )
-- 	for name, tag in pairs( ConstraintEditor.netTags ) do
-- 		if tag == netTag then return name end
-- 	end
-- 	return "UNKNOWN"
-- end


-- local function netDebug( isDebugHeader, isSender, netTag, args )
-- 	if isDebugHeader then
-- 		local text1, text2 = "SERVER", "CLIENT"
-- 		if ( CLIENT and isSender ) or ( SERVER and not isSender ) then
-- 			text1, text2 = text2, text1
-- 		end
-- 		print( "\n----- Constraint Editor net debug -----\n" )
-- 		print( text1 .. " tells " .. text2 .. " to " .. getNetTagName( netTag ) .. "(" .. netTag .. ")" )
-- 	end
-- 	if args then PrintTable( { args = args } ) end
-- 	print( "" )
-- end


-- Returns how many bits are needed to represent the given number as an unsigned integer
local function getUIntBitCount( number )
	return math.max(1, math.ceil( math.log( number + 1, 2 ) ) )
end


ConstraintEditor.netBitCount	= {
	TAG			= getUIntBitCount( table.Count( ConstraintEditor.netTags ) - 1 ),
	ENT_ID		= MAX_EDICT_BITS,				-- Up to 8192 entities can exist. This means indexes probably go up to 8191, but i use 8192 to be safe (even if it's one more bit)
	CREATION_ID	= getUIntBitCount( 10000000 ),	-- https://wiki.facepunch.com/gmod/Entity:GetCreationID
	PHYS_NUM	= getUIntBitCount( 127 ),		-- 128 bones per entity max (TODO: needs source)
	CONSTR_ARGS = getUIntBitCount( 100 ),		-- arbitrary (it's often at most around 15)
}
local BIT_COUNT					= ConstraintEditor.netBitCount
BIT_COUNT.BIT_COUNT_CREATION_ID	= getUIntBitCount( BIT_COUNT.CREATION_ID )


local netWriteFuncs	= setmetatable( {
	[TYPE_VECTOR]	= function( t, v ) net.WriteUInt( t, 8 ) ConstraintEditor.NetWritePreciseVector( v ) end,
}, { __index = net.WriteVars } )

local netReadFuncs	= setmetatable( {
	[TYPE_VECTOR]	= function() return ConstraintEditor.NetReadPreciseVector() end,
}, { __index = net.ReadVars } )

function ConstraintEditor.NetWriteType( v )
	local typeID = IsColor( v ) and TYPE_COLOR or TypeID( v )
	netWriteFuncs[typeID]( typeID, v )
end

function ConstraintEditor.NetReadType()
	return netReadFuncs[net.ReadUInt( 8 )]()
end


-- Write the 3 components of a vector as floats
-- Useful because net.WriteVector won't go past 1 decimal precision
--
-- Arguments:
--	vec (Vector): The vector to write
function ConstraintEditor.NetWritePreciseVector( vec )
	for i = 1, 3 do net.WriteFloat( vec[i] ) end
end


-- Get a vector by reading 3 floats
--
-- Returns:
--	vec (Vector)
function ConstraintEditor.NetReadPreciseVector()
	return Vector( net.ReadFloat(), net.ReadFloat(), net.ReadFloat() )
end


-- Write many constraint creation IDs efficiently
-- Note that this won't be more efficient than writing directly if there's just 1 ID to write
-- Also, the farther apart the IDs are, the less efficient this method is
-- Examples of when it's not more efficient:
--	1 ID
--	2 IDs, with a ID diff of 512 or more
--	3 IDs, with a ID diff of 16384 or more
--	4 IDs, with a ID diff of 65536 or more
--	8 IDs, with a ID diff of about 1048576 or more
--	100 IDs, with a ID diff of 8388608 or more
-- Keep in mind that ID diffs of more than a few thousand are very unlikely.
--
-- Arguments:
--	constrIDs (table): A table whose keys are the constraint creation IDs to send
--	addCount = true (boolean): Only if true, adds the number of IDs at the start
function ConstraintEditor.NetWriteConstrIDs( constrIDs, addCount )

	if addCount == nil then addCount = true end

	-- theoretically (untested) hits the 64 kB limit between about 2664 constraints (worst case), and about 4919 constraints (best case, diff of 1 between each constr ID.)

	if not constrIDs then return end

	-- maxConstrID could simply be set to 10 million initially since that's the max value for a creation id
	local constrCount, minConstrID, maxConstrID = 0, math.huge, 0

	for constrID, _ in pairs( constrIDs ) do
		constrCount = constrCount + 1
		if constrID < minConstrID then minConstrID = constrID end
		if constrID > maxConstrID then maxConstrID = constrID end
	end

	if constrCount == 0 then return end

	local diff			= maxConstrID - minConstrID
	local diffBitCount	= getUIntBitCount( diff )

	if addCount then
		net.WriteUInt( constrCount, BIT_COUNT.ENT_ID )				-- 14 bits
	end

	net.WriteUInt( minConstrID, BIT_COUNT.CREATION_ID )				-- 24 bits
	net.WriteUInt( diffBitCount, BIT_COUNT.BIT_COUNT_CREATION_ID )	-- 5 bits

	for constrID, _ in pairs( constrIDs ) do
		net.WriteUInt( constrID - minConstrID, diffBitCount )
	end

end
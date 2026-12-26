-- TODO BUG IMPORTANT:	worst case scenario (sending N pulleys) we get a bit count of:
--			56+453N, which overflows the buffer at 1157 constraints or so
--			if we use net.WriteVector the cost can be reduced to 56+327N which means 1839 constraints max
-- New all-in-one function since we always directly send surface constraint data to client and never use it elsewhere serverside
function ConstraintEditor.NetWriteConstrsPreview( constrs )

	local constrsPreview	= {}
	local constrTypeCount	= 0

	for _, constr in pairs( constrs ) do

		local constrType = constr.Type

		if constrType then

			local constrID			= constr:GetCreationID()
			local constrTypeData	= constrsPreview[constrType]

			if not constrTypeData then
				constrTypeData					= { count = 0, values = {} }
				constrsPreview[constrType]		= constrTypeData
				constrTypeCount					= constrTypeCount + 1
			end

			constrTypeData.count			= constrTypeData.count + 1
			constrTypeData.values[constrID]	= {
				-- entities
				constr.Ent1 or NULL,
				constr.Ent2 or constr.Ent4 or NULL,
				-- bones
				constr.Bone or constr.Bone1 or 0,
				constr.Bone2 or constr.Bone4 or 0,
				constr.LocalAxis and true or false,
				-- positions
				constr.LPos1,
				constr.LocalAxis or constr.LPos2 or constr.LPos4 or constr.LPos,
				constr.WPos2,
				constr.WPos3,
			}

		end

	end

	local bitsPhysNum		= ConstraintEditor.netBitCount.PHYS_NUM
	local bitsCreationID	= ConstraintEditor.netBitCount.CREATION_ID

	-- TODO: magic number here
	net.WriteUInt( constrTypeCount, 6 )

	for constrType, constrTypeData in pairs( constrsPreview ) do

		net.WriteString( constrType )
		net.WriteUInt( constrTypeData.count, ConstraintEditor.netBitCount.ENT_ID )

		for constrID, values in pairs( constrTypeData.values ) do

			net.WriteUInt( constrID, bitsCreationID )

			-- 2 entities
			for i = 1, 2 do
				net.WriteEntity( values[i] )
			end

			-- 2 bones
			for i = 3, 4 do
				net.WriteUInt( values[i], bitsPhysNum )
			end

			-- true <=> the 2nd local position is local to the 1st entity instead of the 2nd
			net.WriteBool( values[5] )

			-- 2 local positions, 2 world positions
			for i = 6, 9 do
				-- TODO: it seems possible to write the booleans for positions only once per constr type?
				if values[i] then
					net.WriteBool( true )
					ConstraintEditor.NetWritePreciseVector( values[i] )
				else
					net.WriteBool( false )
				end
			end
		end
	end
end
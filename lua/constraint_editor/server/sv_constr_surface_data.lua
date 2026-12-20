-- New all-in-one function since we always directly send surface constraint data to client and never use it elsewhere serverside
function ConstraintEditor.NetWriteSurfaceConstrsData( constrs )

	local surfaceConstrsData	= {}
	local constrTypeCount		= 0

	for _, constr in pairs( constrs ) do

		local constrType = constr.Type

		if constrType then

			local constrID			= constr:GetCreationID()
			local constrTypeData	= surfaceConstrsData[constrType]

			if not constrTypeData then
				constrTypeData					= { count = 0, values = {} }
				surfaceConstrsData[constrType]	= constrTypeData
				constrTypeCount					= constrTypeCount + 1
			end

			constrTypeData.count			= constrTypeData.count + 1
			constrTypeData.values[constrID]	= {
				-- entities
				constr.Ent1 or game.GetWorld(),
				constr.Ent2 or constr.Ent4 or game.GetWorld(),
				-- bones
				constr.Bone or constr.Bone1 or 0,
				constr.Bone2 or constr.Bone4 or 0,
				-- positions
				constr.LPos1,
				constr.LPos2 or constr.LPos4 or constr.LPos,
				constr.WPos2,
				constr.WPos3,
				constr.LocalAxis
			}

		end

	end

	-- TODO: magic number here
	net.WriteUInt( constrTypeCount, 6 )

	for constrType, constrTypeData in pairs( surfaceConstrsData ) do

		net.WriteString( constrType )
		net.WriteUInt( constrTypeData.count, ConstraintEditor.netBitCounts.ENT_ID )

		for constrID, values in pairs( constrTypeData.values ) do

			net.WriteUInt( constrID, ConstraintEditor.netBitCounts.CREATION_ID )

			for i = 1, 2 do
				net.WriteEntity( values[i] )
			end
			for i = 3, 4 do
				net.WriteUInt( values[i], ConstraintEditor.netBitCounts.PHYS_NUM )
			end
			-- TODO: it seems possible to use the booleans for positions per constr type instead of per constr id?
			for i = 5, 9 do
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
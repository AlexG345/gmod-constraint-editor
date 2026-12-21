-- This addon, at its core, uses the same functions as the duplicator to create constraints.
-- The duplicator uses functions from the global constraint table to create constraints, at least in most cases (constraints from addons might be different)
-- Thus there are two methods of "easily" creating constraints, the second one is untested and unused in this addon:
--	duplicator.ConstraintType[constrType](unpack(constrData))
--	constraint[constrType](unpack(constrData))
-- Note: constrData is a constraint data that uses numerical keys. Check constraint_editor/sv_constr_data.lua file for more information on constraint data.

-- A complete list of constraint factory functions and their arguments can be found here: https://wiki.facepunch.com/gmod/constraint
-- 	e.g. constraint.Weld (https://wiki.facepunch.com/gmod/constraint.Weld)


local NT = ConstraintEditor.netTags


-------------------------------------------
--  Constraint Data Position Transforms  --
-------------------------------------------


-- Change the entities from a constraint data while preserving all found positions in worldspace
--
-- Arguments:
--	constrData (table): Constraint data that must use string keys
--	mats (table): Optional table whose keys are entities found in newEntities (arg) and values matrices representing a translation/rotation.
--		Will be used in place of the respective entities world transform matrices.
--	newEntities (table): Sequential table containing first entity and second entity for the positions to be relative to
--
-- Returns:
--	constrData (table): Constraint data with new entities and appropriately transformed positions
local function LocalToLocalConstrData( constrData, mats, newEntities, newBones )

	local entKeys		= ConstraintEditor.GetConstrEntKeys( constrData )
	local posKeys		= ConstraintEditor.GetConstrPosKeys( constrData )
	local boneKeys		= ConstraintEditor.GetConstrBoneKeys( constrData )

	for i, entKey in pairs( entKeys ) do

		local boneKey	= boneKeys[i]

		local ent		= constrData[entKey] or constrData[i]
		local bone		= constrData[boneKey] or 0

		local phys		= ( ent:GetPhysicsObjectCount() > 1 ) and ent:GetPhysicsObjectNum( bone )
		if not IsValid( phys ) then phys = nil end

		local newEnt	= newEntities and ( newEntities[entKey] or newEntities[i] )
		local newBone	= newBones and ( newBones[boneKey] or newBones[i] )
		local newPhys	= newBone and ( newEnt:GetPhysicsObjectCount() > 1 ) and newEnt:GetPhysicsObjectNum( newBone )
		if not IsValid( newPhys ) then newPhys = nil end

		if newEnt then constrData[entKey] = newEnt end
		if boneKey and newBone then constrData[boneKey] = newBone end

		local mat		= ( phys and ( mats[phys] or phys:GetPositionMatrix() ) ) or mats[ent] or ent:GetWorldTransformMatrix()
		local newMat	= ( newPhys and ( mats[newPhys] or newPhys:GetPositionMatrix() ) ) or mats[newEnt] or newEnt:GetWorldTransformMatrix()

		if mat == newMat then continue end

		local transform = newMat:GetInverseTR()
		transform:Mul( mat )

		for _, posKey in pairs( posKeys[i] ) do

			local localPos = constrData[posKey]
			constrData[posKey] = transform * localPos

		end

	end

end




--------------------------------
--    BuildDupeInfo Helpers   --
--------------------------------


local function overwriteInfoFromConstrCreationTime( BuildDupeInfo, mats, entities, bones )

	if not BuildDupeInfo then return end

	table.Empty( BuildDupeInfo )

	local entCount = #entities
	if not IsValid( entities[1] ) then return end

	if entities[2] and entities[1] == entities[2] then return end

	for i, ent in ipairs( entities ) do

		if i > 2 then break end -- normally should never happen
		if ent:IsWorld() then continue end

		local entMat	= mats[ent] or ent:GetWorldTransformMatrix()
		local entPos	= entMat:GetTranslation()

		BuildDupeInfo["Ent" .. i .. "Ang"] = entMat:GetAngles()

		if entCount > 1 then
			if i == 1 then
				BuildDupeInfo.Ent1Pos	= entPos
			else
				BuildDupeInfo.EntityPos	= BuildDupeInfo.Ent1Pos - entPos
			end
		end

		local bone = bones[i]
		if bone and ent:GetPhysicsObjectCount() > 1 then
			local boneStr	= "Bone" .. i
			local phys		= ent:GetPhysicsObjectNum( bone )
			if IsValid( phys ) then
				local boneMat						= mats[phys] or phys:GetPositionMatrix()
				BuildDupeInfo[boneStr]				= bone
				BuildDupeInfo[boneStr .. "Angle"]	= boneMat:GetAngles()
				BuildDupeInfo[boneStr .. "Pos"]		= boneMat:GetTranslation() - entPos
			end
		end

	end

end


-- Creates a deep copy of a BuildDupeInfo table, considering that it can contain vectors and angles
local function copyInfoFromConstrCreationTime( BuildDupeInfo )
	if not BuildDupeInfo then return end
	local newBuildDupeInfo = {}
	for k, v in pairs( BuildDupeInfo ) do
		if isvector( v ) then newBuildDupeInfo[k] = Vector( v )
		elseif isangle( v ) then newBuildDupeInfo[k] = Angle( v ) end
	end
	return newBuildDupeInfo
end


---------------------------
--  Entity change (WIP)  --
---------------------------


-- The replaced entity had specific transforms at constraint creation time, which might be different than its current ones
-- The difference between those transforms must be inherited by either the new entity or the other entity.
local function inheritCorrection( mats, otherEnt, otherBone, newEnt, newBone, replacedEnt, replacedBone )

	local replacedPhys	= replacedBone and ( replacedEnt:GetPhysicsObjectCount() > 1 ) and replacedEnt:GetPhysicsObjectNum( replacedBone )
	if not IsValid( replacedPhys ) then replacedPhys = nil end
	local from			= replacedPhys and replacedPhys:GetPositionMatrix() or replacedEnt:GetWorldTransformMatrix()
	local to			= replacedPhys and mats[replacedPhys] or mats[replacedEnt]

	if from ~= to then
		-- Find the entity that can move, if any.
		local correctedEnt = ( not newEnt:IsWorld() ) and newEnt or ( not otherEnt:IsWorld() ) and otherEnt or nil
		if not correctedEnt then return end
		local isOther = correctedEnt == otherEnt

		-- Get the correction. It's different depending on which entity it's applied on.
		if isOther then from, to = to, from end
		local correction = to * from:GetInverseTR()

		-- Save the new transform for the entity that got corrected.
		mats[correctedEnt] = correction * ( mats[correctedEnt] or correctedEnt:GetWorldTransformMatrix() )

		-- Get the new transform for the bone (physobj) that got corrected, if needed.
		if correctedEnt:GetPhysicsObjectCount() > 1 then
			local correctedPhys = correctedEnt:GetPhysicsObjectNum( isOther and otherBone or newBone )
			-- TODO: might need to return from here if invalid phys? need to test if the constraint breaks or won't get created or something else if we keep going
			if IsValid( correctedPhys ) then
				mats[correctedPhys] = correction * ( mats[correctedPhys] or correctedPhys:GetPositionMatrix() )
			end
		end

	end

	return true

end


-- Arguments:
--	newConstrData (table): Table with the new values EXCEPT entities and bones
local function restoreConstrBehaviorAfterEntChange(
		newConstrData, BuildDupeInfo,
		entIndex, replacement,
		entKeys, boneKeys,
		preserveLocalBehavior
	)

	local oldEnt, oldBone	= replacement.old.ent, replacement.old.bone
	local newEnt, newBone	= replacement.new.ent, replacement.new.bone

	if not ( isentity( oldEnt ) and isentity( newEnt ) ) or ( oldEnt == newEnt and oldBone == newBone ) then return end

	local otherEntIndex = 1 + entIndex % 2
	local otherEnt		= newConstrData[entKeys[otherEntIndex]] or game.GetWorld()
	local otherBone		= newConstrData[boneKeys[otherEntIndex]] or 0

	-- Get the positions and angles the old entities must be at during constraint creation
	local mats = ConstraintEditor.GetMatricesFromConstrCreation( BuildDupeInfo, newConstrData, entKeys, boneKeys )
	local hasInfo = istable( mats )
	mats = mats or {}
	-- TODO BUG IMPORTANT: pre fix this didn't work for MAKE SPHERICAL ents since they don't have builddupeinfo?
	-- or {} was added since we don't stop anymore
	-- if not mats then return end

	if preserveLocalBehavior then
		-- Do as if the new entity had the replaced entity transforms then make the constraint data local to the new entity
		mats[newEnt] = mats[oldEnt]
		LocalToLocalConstrData( newConstrData, mats, { newEnt, newEnt } )
		mats[newEnt] = nil
	end

	-- TODO: the ent comparison is a fix for a bug where you transfer locally ent1 then transfer globally (world-pos) ent2 to the same ent
	-- is this fix good or does this bug stem from another place?
	local doInheritCorrection = hasInfo and ( newEnt ~= otherEnt )
	if doInheritCorrection and not inheritCorrection( mats, otherEnt, otherBone, newEnt, newBone, oldEnt, oldBone ) then
		return
	end

	if preserveLocalBehavior and not otherEnt:IsWorld() then
		local newEntCurrentMat	= newEnt:GetWorldTransformMatrix()
		local correction		= oldEnt:GetWorldTransformMatrix() * newEntCurrentMat:GetInverseTR()
		mats[newEnt]			= correction * ( mats[newEnt] or newEntCurrentMat )
		mats[otherEnt]			= correction * mats[otherEnt]
	end

	local entities	= { [entIndex] = newEnt, [otherEntIndex] = otherEnt }
	local bones		= { [entIndex] = newBone, [otherEntIndex] = otherBone }

	LocalToLocalConstrData( newConstrData, mats, entities, bones )

	overwriteInfoFromConstrCreationTime( BuildDupeInfo, mats, entities, bones )

end





-- Attempts to modify data so that a new constraint created using constrData preserves a certain behavior despite having changed entities:
--	with transferMode set to 1: Behavior preservation in World coordinates
--	with transferMode set to 2: Behavior preservation from replacedEnt to newEnt Local coordinates
local function restoreConstrBehaviorAfterEntsChange( constrData, newConstrData, BuildDupeInfo, transferMode )

	if not ( constrData and newConstrData ) then return end

	local entKeys	= ConstraintEditor.GetConstrEntKeys( newConstrData )
	local boneKeys	= ConstraintEditor.GetConstrBoneKeys( newConstrData )
	local update	= false

	local preserveLocalBehavior = transferMode == 2

	local replacements = {}
	for entIndex, entKey in pairs( entKeys ) do

		local boneKey	= boneKeys[entIndex]
		local oldEnt, oldBone = constrData[entKey], constrData[boneKey]

		replacements[entIndex] = {
			old	= {
				ent		= oldEnt,
				bone	= oldBone
			},
			new	= {
				ent		= newConstrData[entKey],
				bone	= newConstrData[boneKey]
			}
		}

		newConstrData[entKey]	= oldEnt
		newConstrData[boneKey]	= oldBone

	end

	for entIndex, entKey in pairs( entKeys ) do

		update = restoreConstrBehaviorAfterEntChange(
			newConstrData, BuildDupeInfo,
			entIndex, replacements[entIndex],
			entKeys, boneKeys,
			preserveLocalBehavior
		) or update

	end

end


-- Lets you replace the entities of multiple constraints while trying to preserve the constraints' behaviors (if they break by doing so, does nothing)
-- This is used to transfer constraints.
--
-- Arguments:
-- attachsChange (table): Table whose keys are the replaced entities / constraint data entities' indexes and values the new attachs (new entity and/or new bone):
--	If the key is an entity, any occurence of that entity in the constraints data will be targetted
--	If the key is 1 (resp. 2), the first (resp. second) entity in the constraints data will be targetted (with lower priority than entity key)
-- constrs (table): Table who values are the targetted constraints
-- ply (Player): Player responsible for this call
-- delete (boolean): Delete the old constraints if the new ones are valid
function ConstraintEditor.ChangeConstrsAttachs( attachsChange, constrs, ply, delete )

	local newConstrsData = {}

	for _, constr in pairs( constrs ) do

		-- Do not remove this check: if the constraint is something like the slideconstraint for winches, it doesn't have a Type key
		-- and we do not want to edit this sort of constraint
		if not constr.Type then continue end

		local entKeys		= ConstraintEditor.GetConstrEntKeys( constr )
		local boneKeys		= ConstraintEditor.GetConstrBoneKeys( constr )
		local newConstrData	= {}

		for entIndex, entKey in pairs( entKeys ) do

			local ent			= constr[entKey]
			local attachChange	= attachsChange[ent] or attachsChange[entIndex]

			if not attachChange then continue end

			local newEnt, newBone	= attachChange.ent, attachChange.bone

			if newEnt and newEnt ~= ent then
				newConstrData[entKey]	= newEnt
			end

			if newBone then
				local boneKey	= boneKeys[entIndex]
				local bone		= constr[boneKey]
				if newBone ~= bone then
					newConstrData[boneKey]	= newBone
				end
			end

		end

		if next( newConstrData ) then
			newConstrsData[constr] = newConstrData
		end

	end

	if next( newConstrsData ) then
		ConstraintEditor.CreateConstrsFromConstrs( constrs, newConstrsData, ply, true, true, delete )
	end

end


---------------------------
--  Constraint Creation  --
---------------------------

-- For some constraints, only one can exist per entities and bones combination.
-- This means that sometimes we have to remove the current constraints before "updating them" = creating new ones.
local function removeOldConstrIfNeeded( constr, newConstrData )

	local newConstrDataType = newConstrData.Type
	if newConstrDataType ~= "Weld" and newConstrDataType ~= "NoCollide" then return end

	local comparedKeys = { "Ent1", "Ent2", "Bone1", "Bone2" }
	for _, k in ipairs( comparedKeys ) do
		if constr[k] ~= newConstrData[k] then return end
	end

	local ent = constr.Ent1
	if not ent.Constraints then return end

	for k, v in pairs( ent.Constraints ) do
		if v == constr then
			if constr.deleteonbreak and not newConstrData.deleteonbreak then
				-- Without this ent1 still gets deleted on ent2 removal, though in some
				-- unusual cases something else might've made ent2 delete ent1 on remove.
				-- We ignore those cases here.
				constr.Ent2:DontDeleteOnRemove( ent )
			end
			ent.Constraints[k] = nil
			constr:Remove()
			break
		end
	end
end


-- Create a constraint like the vanilla duplicator does + error message in chat
--
-- Arguments:
--	factory (function): The function to be called to create the constraint
--	constrData (table): Constraint data that uses only numerical keys, to be used as arguments for factory (arg)
--	ply (Player): The player who caused this function call
--	constrType (string): The (very optional) constraint type
--
-- Returns:
--	constr (Entity): The created constraint.
--	rope (Entity (keyframe_rope) | nil): The visual part of the constraint, a keyframe_rope
--
-- TODO: check if it's necessary to return more (e.g. for hydraulic constraint there can be 4 return values: phys_spring, keyframe_rope, gmod_winch_controller, phys_slideconstraint)
local function createConstrBlindly( factory, constrData, ply, constrType )
	local ok, constr, rope = pcall( factory, unpack( constrData, 1, #constrData ) )

	if ply and not ( ok and constr ) then

		constrType			= constrType or constrData.Type or "unknown type"
		local constrID		= constrData.constrID
		local action		= ( constrID and "recreate " or "create " ) .. constrType .. " constraint" .. ( constrID and ( " [" .. constrID .. "]" ) or "" )

		if ok then
			if constr == nil then
				ply:ChatPrint( "Constraint Editor (ERROR): Failed to " .. action .. " because its values would make it visually and physically do nothing!" )
			else
				ply:ChatPrint(
					"Constraint Editor (ERROR): Failed to " .. action .. " due to wrong new properties"
					.. ( ( constrType == "Weld" or constrType == "NoCollide" ) and " or redundancy with another constraint!" or "!" )
				)
			end
		else
			ply:ChatPrint( "Constraint Editor (ERROR): Failed to " .. action .. " for unknown reasons!" )
		end
	end

	return constr, rope
end


-- Credits: based on Advanced Duplicator 2 (https://github.com/wiremod/advdupe2) CreateConstraintFromTable function
-- Create a constraint with usual arguments but also extra data dictating how the involved entities should be positioned before creating the constraint.
-- This is basically like duping a constraint using advanced duplicator 2
--
-- Arguments:
--	constrType (string): The (very optional) constraint type
--	constrData (table): Constraint data that must use string keys
--	BuildDupeInfo (table | nil): Table (created by Advanced Duplicator 2) to restore relative positions and angles
--	duplicatorFunc (function): The function to be called to create the constraint
--	ply (Player): The player who caused this function call
--
-- Returns:
--	constr (Entity): The created constraint.
--	rope (Entity (keyframe_rope) | nil): The visual part of the constraint, a keyframe_rope
--
-- TODO: Check if 'redundant ent motion disabling' can be solved (won't have much impact)
local function createConstrAccurate( constrType, constrData, BuildDupeInfo, duplicatorFunc, ply )

	local desc = ConstraintEditor.GetConstrDescriptor( constrType )
	if not desc then return end

	-- TODO BUG IMPORTANT: (NOTE: this seems to be fixed now???)
	-- 	Spawn two barrels, use a rope between them, select barrel 1, transfer to barrel 2,
	-- 	then select barrel 2, transfer to barrel 1. Barrel 1 goes to barrel 2 pos.

	local restoreMats, restoreMotions = ConstraintEditor.ApplyTransformsSavedAtConstrCreation( BuildDupeInfo, constrData )

	for i, arg in ipairs( desc.Args ) do
		constrData[i], constrData[arg] = constrData[arg], nil
	end

	local constr, rope = createConstrBlindly( duplicatorFunc, constrData, ply, constrType )

	if constr and BuildDupeInfo then constr.BuildDupeInfo = copyInfoFromConstrCreationTime( BuildDupeInfo ) end

	for obj, mat in pairs( restoreMats ) do
		obj:SetAngles( mat:GetAngles() )
		obj:SetPos( mat:GetTranslation() )
	end

	for phys, b in pairs( restoreMotions ) do
		phys:EnableMotion( b )
	end

	return constr, rope
end


-- Create a constraint with usual arguments but also extra data dictating how the involved entities should be positioned before creating the constraint.
-- Also handles sandbox stuff (limits, undo, cleanup) and wire hydraulic controllers
--
-- Arguments:
--	constrData (table): Constraint data that must use string keys
--	BuildDupeInfo (table | nil): Table (created by advanced duplicator 2) to restore relative positions and angles
--	duplicatorFunc (function): The function to be called to create the constraint
--	ply (Player): The player who supposedly owns the created constraint
--	enforceLimits (boolean): Only if true, sandbox limits are checked, which can result in the deletion of the constraint and rope.
--	addUndo (boolean): Only if true, an entry is added to the undo menu for ply (arg).
--
-- Returns:
--	constr (Entity | nil): The created constraint.
--	rope (Entity (keyframe_rope) | nil): The visual part of the constraint, a keyframe_rope
function ConstraintEditor.CreateConstr( constrData, BuildDupeInfo, duplicatorFunc, ply, enforceLimits, addUndo )

	local constrType = constrData.Type

	if not duplicatorFunc then
		local desc = ConstraintEditor.GetConstrDescriptor( constrData )
		duplicatorFunc = desc.Func
	end

	---------- WIRE HYDRAULICS (S) ----------
	-- Prevent the usage of a possibly nonexistent hydraulic controller.
	-- TODO: This should probably be in the sanitize function but would be a bit less efficient?
	local wireController
	if constrType == "WireHydraulic" then
		wireController = constrData.MyCrtl and Entity( constrData.MyCrtl )
		constrData.MyCrtl = nil
	end
	---------- WIRE HYDRAULICS (E) ----------

	local newConstr, newRope = createConstrAccurate( constrType, constrData, BuildDupeInfo, duplicatorFunc, ply )

	-- TODO: check how this interacts with wire controller stuff
	local limitSafe = ConstraintEditor.DoLimitsUndoCleanup( ply, newConstr, newRope, enforceLimits, addUndo )
	if not limitSafe then return end


	---------- WIRE HYDRAULICS (S) ----------
	-- We now need to link the newly created wire hydraulic to the hydraulic controller if it exists.
	if IsValid( wireController ) and wireController:GetClass() == "gmod_wire_hydraulic" then

		-- Unlink the old constraints and the hydraulic controller
		for _, ent in ipairs( { wireController.constraint, wireController.rope } ) do
			if isentity( ent ) then
				if ent.MyCrtl then ent.MyCrtl = -1 end -- if set to nil it's uneditable afterwards
				ent:DontDeleteOnRemove( wireController )
				wireController:DontDeleteOnRemove( ent )
			end
		end

		-- Link the new constraints to the hydraulic controller
		wireController:SetConstraint( newConstr, newRope )
		for _, ent in ipairs( { newConstr, newRope } ) do
			if isentity( ent ) then wireController:DeleteOnRemove( ent ) end -- check if entity exists since rope does not exist if constr width is 0
		end
		newConstr.MyCrtl = wireController:EntIndex()
	end
	---------- WIRE HYDRAULICS (E) ----------


	return newConstr, newRope

end


-- Creates a new constraint by using an existing constraint and some given constraint data
-- What if the existing constraint had been created using different values? That's part of what this function tries to do.
-- Does safety checks for the given constraint data, can optionally delete the old constraint, update players menu...

-- Arguments:
--	constrs (table): The existing constraints the new ones will be based on
--	newConstrData (table): Partial or full constraint data for the new constraints
--	ply (Player): The player who's trying to create the new constraints
--	restoreBehavior (boolean): Try to restore the constraint behavior despite transfering the constraints to other entities
--	sanitize (boolean): Only if true, checks if entities inside newConstrData (arg) can be accessed by ply (arg)
--	delete (boolean): Only if true, deletes the old constraint in case of successful creation of the new constraint
--	setEdited (boolean): Only if true, makes ply (arg) edit the new constraint in case of its successful creation
function ConstraintEditor.CreateConstrsFromConstrs( constrs, newConstrsData, ply, restoreBehavior, sanitize, delete, setEdited )

	if next( constrs ) == nil then return end
	local dataIsShared
	do
		local k = next( newConstrsData )
		if k == nil then return end
		-- Assume that if the key is not an entity (a constraint)
		-- then the new data is the same for all constraints
		dataIsShared = not isentity( k )
	end



	-- If the constraints were "transferred" between entities, we might want to restore their behavior in some way.
	local transferMode = 1
	if restoreBehavior and ply then
		local tool		= ply:GetTool( ConstraintEditor.Mode )
		transferMode	= tool and tool:GetClientNumber( "transfer_mode", 1 ) or 1
	end

	local constrsReplacements = {}

	for _, constr in pairs( constrs ) do

		local newConstrData = dataIsShared and newConstrsData or newConstrsData[constr]
		if not newConstrData then continue end

		local desc, constrType = ConstraintEditor.GetConstrDescriptor( constr )
		-- For each new constraint, we need a copy of the new data since it often
		-- has to be completed with the old data specific to each constraint.
		local newConstrDataCopy		= {}
		local isChanged				= false

		-- Copy then sanitize and complete the new data (using string keys)
		for i, arg in ipairs( desc.Args ) do

			local val		= constr[arg]
			local newVal	= newConstrData[i]

			if newVal == nil then
				newVal = newConstrData[arg]
			end

			if newVal == nil then
				newVal = val
			elseif isentity( newVal ) then
				-- Can the player tool this entity ?
				newVal = ConstraintEditor.AccessEntity( ply, v, 3 ) or val
			end

			if isentity( newVal ) and newVal ~= NULL and newVal:GetClass() == "gmod_anchor" then
				-- Without this, sliders get deleted if they are constrained to the world.
				newVal = duplicator.CreateEntityFromTable( ply, duplicator.CopyEntTable( newVal ) )
			elseif not isChanged and newVal ~= val then
				isChanged = true
			end

			newConstrDataCopy[arg] = newVal
		end

		if delete and not isChanged then continue end

		local BuildDupeInfo = copyInfoFromConstrCreationTime( constr.BuildDupeInfo )

		-- TODO BUG IMPORTANT: the line below causes constraints tied to make spherical ents to revert to their unchanged entities
		if restoreBehavior and isChanged then restoreConstrBehaviorAfterEntsChange( constrData, newConstrDataCopy, BuildDupeInfo, transferMode ) end

		if delete then removeOldConstrIfNeeded( constr, newConstrDataCopy ) end

		newConstrDataCopy.constrID	= constr:GetCreationID()
		newConstrDataCopy.Type		= newConstrData.Type or constrType

		local newConstr = ConstraintEditor.CreateConstr( newConstrDataCopy, BuildDupeInfo, desc.Func, ply, not delete, not delete )
		if newConstr and newConstr:IsValid() then
			constrsReplacements[constr] = newConstr
		end

	end

	-- Menu stuff and deletion
	ConstraintEditor.ReplaceConstrs( constrsReplacements, ply, delete, setEdited )

end


-- Replace (in the access system etc) some constraints with other ones.
-- All of the constraints must be of the same type.
--
-- Arguments
--	constrsReplacements (table): Table whose keys are the constraints to be replaced and values the new ones
--	ply (Player | nil): The player who supposedly owns newConstr (arg)
--	delete (boolean): Delete old constraints if the replacement ones are valid.
--	setEdited (boolean): Make ply (but not other players) select each new valid constraint.
function ConstraintEditor.ReplaceConstrs( constrsReplacements, ply, delete, setEdited )

	if next( constrsReplacements ) == nil then return end

	if ConstraintEditor.NetStartWrite( NT.REGISTER_CONSTRS, ply ) then
		ConstraintEditor.NetWriteSurfaceConstrsData( constrsReplacements )
		net.Send( ply )
	end

	local newConstrs	= {}
	local unregisterNow	= delete and setEdited

	for constr, newConstr in pairs( constrsReplacements ) do

		local newConstrID = ConstraintEditor.RegisterConstr( newConstr )

		if setEdited then
			newConstrs[newConstrID] = true
		end

		if delete then
			constr:Remove()
		end

		if unregisterNow then
			ConstraintEditor.UnregisterConstrQueue[constr:GetCreationID()] = true
		end

	end

	if unregisterNow then
		-- If we don't do this manually, CallOnRemove will handle removing this constr from the system 2 ticks later
		-- This causes unintended behavior (for example, a player will, for at least a tick, have his selection become
		-- twice as big upon updating some constraints, which might trigger the max selection warning clientside)
		ConstraintEditor.UnregisterQueuedConstraints()
	end

	if setEdited then

		local constrType = next( constrsReplacements ).Type

		if ConstraintEditor.NetStartWrite( NT.SELECT_CONSTRS, ply ) then
			ConstraintEditor.NetWriteConstrIDs( newConstrs )
			net.WriteString( constrType )
			net.Send( ply )
		end

	end

end
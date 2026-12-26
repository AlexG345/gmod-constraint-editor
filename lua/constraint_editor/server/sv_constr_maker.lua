-- This addon, at its core, uses the same functions as the duplicator to create constraints.
-- The duplicator uses functions from the global constraint table to create constraints, at least in most cases (constraints from addons might be different)
-- Thus there are two methods of "easily" creating constraints, the second one is untested and unused in this addon:
--	duplicator.ConstraintType[constrType](unpack(constrData))
--	constraint[constrType](unpack(constrData))
-- Note: constrData is a constraint data that uses numerical keys. Check constraint_editor/sv_constr_data.lua file for more information on constraint data.

-- A complete list of constraint factory functions and their arguments can be found here: https://wiki.facepunch.com/gmod/constraint
-- 	e.g. constraint.Weld (https://wiki.facepunch.com/gmod/constraint.Weld)


local NT = ConstraintEditor.netTags




---------------
--  Helpers
---------------


local function getPhysIfRelevant( ent, bone )
	local phys = bone and ent:GetPhysicsObjectCount() > 1 and ent:GetPhysicsObjectNum( bone )
	return ( phys and phys:IsValid() and phys ) or nil
end

-- CC stands for 'Constraint Creation':
local function getTransform( ent, phys, mats )
	if phys then
		return mats and mats[phys] or phys:GetPositionMatrix()
	end
	return mats and mats[ent] or ent:GetWorldTransformMatrix()
end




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

		local replacedEnt	= constrData[entKey] or constrData[i]
		local replacedPhys	= getPhysIfRelevant( replacedEnt, constrData[boneKey] or 0 )
		local newEnt		= newEntities and ( newEntities[entKey] or newEntities[i] )
		local newBone		= newBones and ( newBones[boneKey] or newBones[i] )
		if not newEnt then continue end

		local newPhys		= getPhysIfRelevant( newEnt, newBone )

		if newEnt then constrData[entKey] = newEnt end
		if boneKey and newBone then constrData[boneKey] = newBone end

		local replacedCC	= getTransform( replacedEnt, replacedPhys, mats )
		local newCC			= getTransform( newEnt, newPhys, mats )

		if replacedCC == newCC then continue end


		-- newCC * ( correction * localPos ) = replacedCC * localPos
		-- newCC * correction = replacedCC
		-- correction = newCC^-1 * replacedCC

		local correction = newCC:GetInverseTR()
		correction:Mul( replacedCC )

		for _, posKey in pairs( posKeys[i] ) do
			constrData[posKey] = correction * constrData[posKey]
		end

	end

end




--------------------------------
--	BuildDupeInfo Helpers   --
--------------------------------


local function overwriteInfoFromConstrCreationTime( BuildDupeInfo, mats, entities, bones )

	if not BuildDupeInfo then return end

	table.Empty( BuildDupeInfo )

	if not IsValid( entities[1] ) then return end

	local entCount = #entities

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
		newBuildDupeInfo[k] = isvector( v ) and Vector( v ) or isangle( v ) and Angle( v ) or v
	end
	return newBuildDupeInfo
end


---------------------------
--  Entity change (WIP)  --
---------------------------





local function preMulMats( mats, ent, phys, mul )
	mats[ent] = mul * getTransform( ent, nil, mats )
	if phys then
		mats[phys] = mul * getTransform( nil, phys, mats )
	end
end

-- World space transforms are saved at constraint creation time, per entity.
-- We can't blindly gave that absolute transform to the new entity, a correction must be made.
-- Sometimes the new entity cannot move (if it's the world) while the replaced one could:
-- in that case we have to do some hacky stuff.
--
-- Also, note that physobjs are used instead of entities whenever advdupe2 does it =~ whenever an ent has more than 1 physobj
-- This makes sense as constraints are between physobjs, meaning that restoring only the entity when it has more than 1 physobj would be ambiguous
--
-- Arguments:
--	newConstrData (table): Table with the new values EXCEPT entities and bones
local function restoreConstrBehaviorAfterEntChange(
		newConstrData, BuildDupeInfo,
		entIndex, replacement,
		entKeys, boneKeys,
		transferMode
	)

	local replacedEnt, replacedBone	= replacement.old.ent, replacement.old.bone
	local newEnt, newBone			= replacement.new.ent, replacement.new.bone

	if not ( isentity( replacedEnt ) and isentity( newEnt ) ) or ( replacedEnt == newEnt and replacedBone == newBone ) then return end

	local otherEntIndex = 1 + entIndex % 2
	local otherEnt		= newConstrData[entKeys[otherEntIndex]] or game.GetWorld()
	local otherBone		= newConstrData[boneKeys[otherEntIndex]] or 0

	-- Get the positions and angles the old entities must be at during constraint creation
	-- Remember that newConstrData has been modified beforehand to not contain new entities!
	local mats			= ConstraintEditor.GetMatricesFromConstrCreation( BuildDupeInfo, newConstrData, entKeys, boneKeys ) or {}

	local newPhys		= getPhysIfRelevant( newEnt, newBone )
	local otherPhys		= getPhysIfRelevant( otherEnt, otherBone )
	local replacedPhys	= getPhysIfRelevant( replacedEnt, replacedBone )

	local replacedNow	= getTransform( replacedEnt, replacedPhys )
	local replacedCC	= getTransform( replacedEnt, replacedPhys, mats )


	local newCanMove	= not newEnt:IsWorld()
	local otherCanMove	= not otherEnt:IsWorld()
	local mustCorrect	= newEnt ~= otherEnt and ( newCanMove or otherCanMove ) and replacedNow ~= replacedCC
	local moveableEnt	= newCanMove and newEnt or otherEnt
	local moveablePhys	= newCanMove and newPhys or otherPhys

	-- TODO: Find out if we should return here.
	-- TODO: Should mats be emptied if we return?
	-- if mustCorrect and not ( newCanMove or otherCanMove ) then return end

	if mustCorrect then

		-- From the perspective of new (and other) these two things are the same:
		--	Moving/rotating new by how replaced would have been moved/rotated
		--	Moving/rotating other in the 'inverse' of how replaced would have been moved/rotated
		-- Of course from the world's perspective these two things are not the same, which can cause issues:
		-- TODO: test with world and adv ballsockets, see what happens...
		local to, from = replacedCC, replacedNow

		if not newCanMove then to, from = from, to end

		preMulMats( mats, moveableEnt, moveablePhys, to * from:GetInverseTR() )

		-- replaced transforms are still used after! update them or things WILL go wrong
		if not newCanMove then preMulMats( mats, replacedEnt, replacedPhys, to * from:GetInverseTR() ) end
	end

	-- TODO: this is broken
	-- if preserveLocalBehavior is true:
	--	restore like usual, THEN
	--	parent the constraint to the replaced entity??
	--	then directly set parent to new entity instead?
	--	parent other to new and move new to old (90% sure this is true), more precisely:
	--
	--	if both can move:,
	--		move newCC to replacedCC, other follows along replacedCC
	--		correction = replacedCC * newCC^-1, premul to newCC, otherCC (this is what we do rn)
	--
	--	if only other can move:
	-- 		move replacedCC to newCC, other follows along replacedCC
	--		correction = newCC * replacedCC^-1, premul to replacedCC, otherCC (will break advbs angles?)
	--
	--	if only new can move:
	-- 		move newCC to replacedCC, other cannot follow along so  WRONG?: < inverse correct newCC which means NOTHING happens! >
	if transferMode == 3 then
		-- preserve local behavior

		local correction

		LocalToLocalConstrData( newConstrData, mats, { replacedEnt, replacedEnt } )
		for _, entKey in ipairs( entKeys ) do
			newConstrData[entKey]	= newEnt
		end

		local to, from = getTransform( replacedEnt, replacedPhys, mats ), getTransform( newEnt, newPhys, mats )

		if not newCanMove then to, from = from, to end

		correction = to * from:GetInverseTR()

		if otherCanMove then
			preMulMats( mats, otherEnt, otherPhys, correction )

			if newCanMove then
				preMulMats( mats, newEnt, newPhys, correction )
			else
				preMulMats( mats, replacedEnt, replacedPhys, correction )
			end
		end
	end

	local entities	= { [entIndex] = newEnt, [otherEntIndex] = otherEnt }
	local bones		= { [entIndex] = newBone, [otherEntIndex] = otherBone }

	if transferMode == 1 then
		newConstrData[entKeys[entIndex]] = newEnt
		newConstrData[boneKeys[entIndex]] = newBone or 0
	else
		LocalToLocalConstrData( newConstrData, mats, entities, bones )
	end

	mats[replacedEnt] = nil
	if replacedPhys then mats[replacedPhys]	= nil end

	overwriteInfoFromConstrCreationTime( BuildDupeInfo, mats, entities, bones )

end





-- Attempts to modify data so that a new constraint created using constrData preserves a certain behavior despite having changed entities:
--	with transferMode set to 1: Behavior preservation in World coordinates
--	with transferMode set to 2: Behavior preservation from replacedEnt to newEnt Local coordinates
local function restoreConstrBehaviorAfterEntsChange( constr, newConstrData, BuildDupeInfo, transferMode )

	if not ( constr and newConstrData ) then return end

	local entKeys	= ConstraintEditor.GetConstrEntKeys( newConstrData )
	local boneKeys	= ConstraintEditor.GetConstrBoneKeys( newConstrData )
	local update	= false

	local replacements = {}
	for entIndex, entKey in pairs( entKeys ) do

		local boneKey			= boneKeys[entIndex]
		local oldEnt, oldBone	= constr[entKey], constr[boneKey]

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
			transferMode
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
-- This means that sometimes we have to remove existing constraints before "updating them" = creating new ones.
local function removeOldConstrIfNeeded( constr, newConstrData )

	local t1 = constr.Type
	local t2 = newConstrData.Type or t1

	if t1 ~= t2 or t1 ~= "Weld" and t1 ~= "NoCollide" then return end

	local bones = {
		[constr.Ent1] = constr.Bone1,
		[constr.Ent2] = constr.Bone2
	}

	if (
		bones[newConstrData.Ent1] ~= newConstrData.Bone1
		or bones[newConstrData.Ent2] ~= newConstrData.Bone2
	) then return end


	if constr.deleteonbreak then
		-- Without this ent1 still gets deleted on ent2 removal, though in some
		-- unusual cases something else might've made ent2 delete ent1 on remove.
		-- We ignore those cases here.
		constr.Ent2:DontDeleteOnRemove( constr.Ent1 )
	end
	-- prevent finding it
	constr.Ent1 = nil
	constr:Remove()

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

	if not ok then return end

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


-- Creates new constraints based on existing constraints and using new properties
-- This function tries to solve this problem: what would someone except if some existing constraints had been created using different values?
-- This includes safety checks for the new properties, optionally deleting the existing constraint, updating the player's menu... and a lot more.

-- Arguments:
--	constrs (table): Existing constraints
--	newConstrsData (table): Either new properties or table whose keys are constraints and values new properties
--	ply (Player): The player who's trying to create the new constraints
--	restoreBehavior (boolean): Try to restore the constraint behavior in case entities/bones were changed (= constraint transfer)
--	sanitize (boolean): Check if entities in the new properties can be accessed by the player
--	delete (boolean): Delete the old constraint each time a new constraint based on it was successfully created
--	setEdited (boolean): Make the player select all sucessfully created constraints
function ConstraintEditor.CreateConstrsFromConstrs( constrs, newConstrsData, ply, restoreBehavior, sanitize, delete, setEdited )

	if next( constrs ) == nil then return end

	-- Assume that if the key is not an entity (a constraint)
	-- then the new data is the same for all constraints
	local dataIsShared = not isentity( next( newConstrsData ) )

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
			elseif sanitize and isentity( newVal ) then
				-- Can the player tool this entity ?
				newVal = ConstraintEditor.AccessEntity( ply, newVal, 3 ) or val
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
		if restoreBehavior and isChanged then restoreConstrBehaviorAfterEntsChange( constr, newConstrDataCopy, BuildDupeInfo, transferMode ) end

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
		ConstraintEditor.NetWriteConstrsPreview( constrsReplacements )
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
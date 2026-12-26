local mode = TOOL.Mode
ConstraintEditor.Mode = mode


if CLIENT then

	TOOL.Category		= "Constraints"
	TOOL.Name			= "Constraint Editor"
	TOOL.ClientConVar	= {
		["hud_constr_type_display"]	= "name",
		["hud_show_ids"]			= 1,
		["hud_show_lines"]			= 1,
		["hud_show_halos"]			= 1,
		["hud_beam_width_min"]		= 1,
		["hud_icon_size"]			= 12,
		["transfer_mode"]			= 2,
		["transfer_delete"]			= 1,
		["hud_always_show"]			= 0,
	}

	local information	= {
		{
			{ name = "left0" }
		},
		{
			{ name = "left" },
			{ name = "left_shift",	icon = "gui/lmb.png" },
			{ name = "right",		icon = "gui/rmb.png" },
			{ name = "right_shift" },
			{ name = "reload1" },
		},
		{
			{ name = "left"	},
			{ name = "left_shift",	icon = "gui/lmb.png" },
			{ name = "right",		icon = "gui/rmb.png" },
			{ name = "right_shift" },
			{ name = "reload2" },
		}

	}

	function TOOL:UpdateInformation()
		local constrBrowser	= ConstraintEditor.GetConstrBrowser()
		local editMode		= IsValid( constrBrowser ) and constrBrowser.selectionData.editMode or ConstraintEditor.editModes.NONE
		local id			= (
			editMode ~= ConstraintEditor.editModes.NONE and 3
			or next( ConstraintEditor.constrs ) and 2
			or 1
		)

		self.Information = information[id]
	end

	TOOL.Information		= information[1]
	local languagePrefix	= "tool." .. mode .. "."

	do
		local function l( localPlaceholder, fulltext )
			language.Add( languagePrefix .. localPlaceholder, fulltext )
		end

		l( "listname", "Constraint Editor" )
		l( "name", TOOL.Name )
		l( "desc", "Edit any constraint." )
		l( "left0", "Select an entity that has constraints to see them" )
		l( "left", "Set selection to a single constraint or entity" )
		l( "left_shift", "+ " .. ( input.LookupBinding( "+speed" ) or "Sprint" ) .. ": Select/unselect an extra constraint or entity" )
		l( "right", "Delete a constraint, or clear your selection" )
		l( "right_shift", "+ " .. ( input.LookupBinding( "+speed" ) or "Sprint" ) .. ": Ignore all constraints linked to an entity and unselect it" )
		l( "reload1", "Transfer all constraints linked to your selected entities to a single entity" )
		l( "reload2", "Transfer selected constraints from your selected entities to a single entity" )
	end

	local conVars = TOOL:BuildConVarList()

	function TOOL.BuildCPanel( cPanel )

		cPanel:ToolPresets( mode, conVars )

		local settingsDForm = vgui.Create( "DForm", cPanel )
		cPanel:AddItem( settingsDForm )

			settingsDForm:SetLabel( "Visual settings" )
			settingsDForm:SetPaintBackgroundEnabled( true )
			settingsDForm:SetExpanded( false )

			settingsDForm:CheckBox(
				"Always show",
				mode .. "_hud_always_show"
			):SetTooltip( "Show the HUD even when not holding the tool" )

			settingsDForm:CheckBox( "Show entities' halos", mode .. "_hud_show_halos" )
			settingsDForm:CheckBox( "Show constraints' IDs", mode .. "_hud_show_ids" )
			local showLinesCheckBox = settingsDForm:CheckBox( "Show constraints' lines", mode .. "_hud_show_lines" )

			local linesWidthSlider	= settingsDForm:NumSlider( "Minimum constraint lines width", mode .. "_hud_beam_width_min", 0.4, 20, 1 )

			function showLinesCheckBox:OnChange( checked )
				linesWidthSlider:SetEnabled( checked )
			end


			local constrTypeDisplayComboBox, constrTypeLabel = settingsDForm:ComboBox( "Constraints types' display: ", mode .. "_hud_constr_type_display" )

			constrTypeLabel:SetWide( 140 )
			constrTypeDisplayComboBox:SetTall( 20 )
			constrTypeDisplayComboBox:Dock( TOP )
			constrTypeDisplayComboBox:SetSortItems( false )
			constrTypeDisplayComboBox:AddChoice( "Hidden", "", false, "icon16/cross.png" )
			constrTypeDisplayComboBox:AddChoice( "Icons", "icon", false, "icon16/color_swatch.png" )
			constrTypeDisplayComboBox:AddChoice( "Abbreviated names", "abbr", false, "icon16/style.png" )
			constrTypeDisplayComboBox:AddChoice( "Entire names", "name", false, "icon16/style_add.png" )

			local iconSizeSlider = settingsDForm:NumSlider( "Constraints types' icon size", mode .. "_hud_icon_size", 1, 20, 1 )

			-- This is done like that and not with OnSelect because OnSelect
			-- does not handle convar changes done without using the combo box
			do
				local og = constrTypeDisplayComboBox.SetValue
				function constrTypeDisplayComboBox:SetValue( value )
					og( self, value )
					iconSizeSlider:SetEnabled( value == self:GetOptionTextByData( "icon" ) )
				end
			end

		local transferModeComboBox = cPanel:ComboBox( "Entity swapping:", mode .. "_transfer_mode" )

		transferModeComboBox:SetTall( 20 )
		transferModeComboBox:Dock( TOP )
		transferModeComboBox:SetSortItems( false )
		transferModeComboBox:AddChoice( "No behavior preserved", 1, false, "icon16/link_delete.png" )
		transferModeComboBox:AddChoice( "Worldspace behavior preserved", 2, false, "icon16/world_link.png" )
		transferModeComboBox:AddChoice( "Entity-relative behavior preserved", 3, false, "icon16/package_link.png" )
		transferModeComboBox:SetTooltip( "Choose what happens when you change which entities a constraint is attached to." )


		PrintTable(transferModeComboBox:GetChildren()[1]:GetChildren())

		local transferHelpTexts = {
			"Upon swapping entities, don't try to preserve any specific constraint behavior.",
			"Upon swapping entities, preserve the world-relative constraint behavior.",
			"Upon swapping entities, preserve the entity-relative constraint behavior (from old to new entity). This is experimental."
		}
		local transferHelp = cPanel:ControlHelp( "" )
		do
			local og = transferModeComboBox.SetValue
			function transferModeComboBox:SetValue( value )
				og( self, value )
				transferHelp:SetText( transferHelpTexts[GetConVar( mode .. "_transfer_mode" ):GetInt()] or transferHelpTexts[1] )
			end
		end

		local constrBrowser = vgui.Create( "constraint_editor_constraint_browser" )
		cPanel:AddItem( constrBrowser )

		cPanel.constrBrowser = constrBrowser

		cPanel:InvalidateChildren( true )

	end

	function TOOL:LeftClick() return true end
	function TOOL:RightClick() return true end
	function TOOL:Reload() return true end

else

	function TOOL:LeftClick( trace )

		ConstraintEditor.TryCleanupTables()

		local ply = self:GetOwner()

		if ConstraintEditor.NetStartWrite( ConstraintEditor.netTags.TOOLGUN_LEFT_CLICK, ply ) then
			net.WriteEntity( trace.Entity )
			net.Send( ply )
		end

		return true

	end


	function TOOL:RightClick( trace )

		ConstraintEditor.TryCleanupTables()

		local ply = self:GetOwner()

		if ConstraintEditor.NetStartWrite( ConstraintEditor.netTags.TOOLGUN_RIGHT_CLICK, ply ) then
			net.WriteEntity( trace.Entity )
			net.Send( ply )
		end

		return true

	end


	function TOOL:Reload( trace )

		ConstraintEditor.TryCleanupTables()

		local ply = self:GetOwner()

		if ConstraintEditor.NetStartWrite( ConstraintEditor.netTags.TOOLGUN_RELOAD, ply ) then
			net.WriteEntity( trace.Entity )
			net.WriteUInt( trace.PhysicsBone or 0, ConstraintEditor.netBitCount.PHYS_NUM )
			net.Send( ply )
		end

		return true

	end

end


-- TODO: Check if freeze is produced only clientside when clicking on ent with lots of constraints
-- It seems to be the case but i'm unsure if i need to check FrameTime or engine.TickInterval or something else serverside.
-- Also need to check if freeze happens on other clients
-- function TOOL:Think()
-- 	if FrameTime() > 0.02 then
-- 		print( FrameTime() )
-- 	end
-- end
--!strict
-- Acesso às juntas do R15, seja qual for o tipo: Motor6D (rig clássico) ou
-- AnimationConstraint (rig novo, padrão do Roblox para R15). As poses procedurais
-- (Pose, WeaponPose) escrevem `Transform` por aqui.

export type Joint = {
	instance: Motor6D | AnimationConstraint,
	-- Rotação do referencial da junta no Part0 (C0 no Motor6D, Attachment0 na
	-- AnimationConstraint). Serve para converter um giro "no espaço da parte" para o
	-- espaço da junta.
	frame: CFrame,
}

local RigJoints = {}

local function asJoint(instance: Instance): Joint?
	if instance:IsA("Motor6D") then
		return { instance = instance, frame = instance.C0.Rotation }
	elseif instance:IsA("AnimationConstraint") then
		local attachment = instance.Attachment0
		return { instance = instance, frame = if attachment then attachment.CFrame.Rotation else CFrame.identity }
	end
	return nil
end

-- Primeira junta (Motor6D ou AnimationConstraint) com um dos nomes, na ordem dada.
function RigJoints.find(character: Model, names: { string }): Joint?
	local descendants = character:GetDescendants()
	for _, name in names do
		for _, descendant in descendants do
			if descendant.Name == name then
				local joint = asJoint(descendant)
				if joint then
					return joint
				end
			end
		end
	end
	return nil
end

function RigJoints.getTransform(joint: Joint): CFrame
	return (joint.instance :: any).Transform
end

function RigJoints.setTransform(joint: Joint, transform: CFrame)
	(joint.instance :: any).Transform = transform
end

-- Converte um giro/deslocamento no espaço da parte para o espaço da junta.
function RigJoints.toJointSpace(joint: Joint, offset: CFrame): CFrame
	return joint.frame:Inverse() * offset * joint.frame
end

function RigJoints.isValid(joint: Joint?): boolean
	return joint ~= nil and joint.instance.Parent ~= nil
end

return RigJoints

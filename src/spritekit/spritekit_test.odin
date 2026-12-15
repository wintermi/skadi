#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import "core:log"
import "core:math"
import "core:simd"
import "core:sync"
import CG "core:sys/darwin/CoreGraphics"
import "core:testing"
import "core:thread"
import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"
import MTL "vendor:darwin/Metal"

@(test)
test_odin_scene_delegate_dispatch_and_clear :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	State :: struct {
		update_calls: int,
		finish_calls: int,
		last_time:    f64,
		last_scene:   ^Scene,
	}
	state := State{}

	del := OdinSceneDelegate {
		update = proc "c" (
			self: ^OdinSceneDelegate,
			current_time: NS.TimeInterval,
			scene: ^Scene,
		) {
			s := (^State)(self.user_data)
			s.update_calls += 1
			s.last_time = f64(current_time)
			s.last_scene = scene
		},
		didFinishUpdate = proc "c" (self: ^OdinSceneDelegate, scene: ^Scene) {
			s := (^State)(self.user_data)
			s.finish_calls += 1
			s.last_scene = scene
		},
		user_data = &state,
	}

	scene := Scene.alloc()->initWithSize(CG.Size{320, 240})
	defer scene->release()

	// Drain an inner pool to prove the associated object keeps the delegate alive.
	{
		NS.scoped_autoreleasepool()
		scene->setOdinDelegate(&del)
	}

	testing.expect_value(t, scene->odinDelegate(), &del)

	raw_del := scene->delegate()
	testing.expect(t, raw_del != nil)

	raw_del->update(NS.TimeInterval(12.5), scene)
	raw_del->didFinishUpdateForScene(scene)

	testing.expect_value(t, state.update_calls, 1)
	testing.expect_value(t, state.finish_calls, 1)
	testing.expect_value(t, state.last_time, 12.5)
	testing.expect_value(t, state.last_scene, scene)

	scene->setOdinDelegate(nil)
	testing.expect(t, scene->odinDelegate() == nil)
	testing.expect(t, scene->delegate() == nil)
}

@(test)
test_odin_view_delegate_return_value_and_default :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	State :: struct {
		allow:     bool,
		last_time: f64,
	}
	state := State {
		allow = false,
	}

	del := OdinViewDelegate {
		shouldRenderAtTime = proc "c" (
			self: ^OdinViewDelegate,
			view: ^View,
			time: NS.TimeInterval,
		) -> bool {
			_ = view
			s := (^State)(self.user_data)
			s.last_time = f64(time)
			return s.allow
		},
		user_data = &state,
	}

	view := View.alloc()->initWithFrame(CG.Rect{{0, 0}, {320, 240}})
	defer view->release()

	{
		NS.scoped_autoreleasepool()
		view->setOdinDelegate(&del)
	}

	raw_del := view->delegate()
	testing.expect(t, raw_del != nil)
	testing.expect_value(t, raw_del->view(view, NS.TimeInterval(3.25)), false)
	testing.expect_value(t, state.last_time, 3.25)

	state.allow = true
	testing.expect_value(t, raw_del->view(view, NS.TimeInterval(4.5)), true)
	testing.expect_value(t, state.last_time, 4.5)

	// Nil callback defaults to allowing render.
	del.shouldRenderAtTime = nil
	testing.expect_value(t, raw_del->view(view, NS.TimeInterval(5.0)), true)

	view->setOdinDelegate(nil)
	testing.expect(t, view->odinDelegate() == nil)
}

@(test)
test_scene_graph_hierarchy_and_coordinate_conversion :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	scene := Scene.alloc()->initWithSize(CG.Size{800, 600})
	defer scene->release()

	parent := Node.alloc()->init()
	defer parent->release()
	parent->setPosition(CG.Point{100, 50})
	parent->setScale(2.0)

	child := SpriteNode.alloc()->initWithColor(NS.Color.whiteColor(), CG.Size{20, 20})
	defer child->release()
	child->setPosition(CG.Point{10, -5})

	scene->addChild(parent)
	parent->addChild(child)

	testing.expect(t, child->inParentHierarchy(scene))
	testing.expect_value(t, child->scene(), scene)

	// Local (0, 0) on child -> parent (10, -5) -> scaled by 2 -> (20, -10) + (100, 50) = (120, 40).
	in_scene := scene->convertPoint_fromNode(CG.Point{0, 0}, child)
	testing.expect(t, math.abs(f64(in_scene.x) - 120.0) < 1e-6)
	testing.expect(t, math.abs(f64(in_scene.y) - 40.0) < 1e-6)

	back_local := child->convertPoint_fromNode(in_scene, scene)
	testing.expect(t, math.abs(f64(back_local.x)) < 1e-6)
	testing.expect(t, math.abs(f64(back_local.y)) < 1e-6)
}

@(test)
test_odin_physics_contact_delegate_dispatch_and_clear :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	State :: struct {
		begin_calls: int,
		end_calls:   int,
	}
	state := State{}

	del := OdinPhysicsContactDelegate {
		didBeginContact = proc "c" (self: ^OdinPhysicsContactDelegate, contact: ^PhysicsContact) {
			_ = contact
			s := (^State)(self.user_data)
			s.begin_calls += 1
		},
		didEndContact = proc "c" (self: ^OdinPhysicsContactDelegate, contact: ^PhysicsContact) {
			_ = contact
			s := (^State)(self.user_data)
			s.end_calls += 1
		},
		user_data = &state,
	}

	scene := Scene.alloc()->initWithSize(CG.Size{320, 240})
	defer scene->release()
	world := scene->physicsWorld()
	testing.expect(t, world != nil)

	// Drain an inner pool to prove the associated object keeps the assign delegate alive.
	{
		NS.scoped_autoreleasepool()
		world->setOdinContactDelegate(&del)
	}

	testing.expect_value(t, world->odinContactDelegate(), &del)
	raw_del := world->contactDelegate()
	testing.expect(t, raw_del != nil)

	raw_del->didBeginContact(nil)
	raw_del->didEndContact(nil)
	testing.expect_value(t, state.begin_calls, 1)
	testing.expect_value(t, state.end_calls, 1)

	world->setOdinContactDelegate(nil)
	testing.expect(t, world->odinContactDelegate() == nil)
	testing.expect(t, world->contactDelegate() == nil)
}

@(test)
test_field_node_simd_vector_abi_and_world_sampling :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	scene := Scene.alloc()->initWithSize(CG.Size{400, 400})
	defer scene->release()

	field := FieldNode.linearGravityFieldWithVector(vector_float3{3.5, -2.0, 0.0, 0.0})
	testing.expect(t, field != nil)

	dir := field->direction()
	testing.expect(t, math.abs(f64(simd.extract(dir, 0)) - 3.5) < 1e-4)
	testing.expect(t, math.abs(f64(simd.extract(dir, 1)) - (-2.0)) < 1e-4)

	scene->addChild(field)
	sampled := scene->physicsWorld()->sampleFieldsAt(vector_float3{100.0, 100.0, 0.0, 0.0})
	testing.expect(t, simd.extract(sampled, 0) > 0)
	testing.expect(t, simd.extract(sampled, 1) < 0)
}

@(test)
test_physics_world_spatial_queries :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	scene := Scene.alloc()->initWithSize(CG.Size{400, 400})
	defer scene->release()

	node := Node.alloc()->init()
	defer node->release()
	node->setPosition(CG.Point{100, 100})

	body := PhysicsBody.bodyWithCircleOfRadius(20)
	body->setDynamic(false)
	node->setPhysicsBody(body)
	scene->addChild(node)

	world := scene->physicsWorld()
	hit := world->bodyAtPoint(CG.Point{105, 105})
	testing.expect_value(t, hit, body)
	testing.expect(t, world->bodyAtPoint(CG.Point{250, 250}) == nil)

	ray_hit := world->bodyAlongRayStart(CG.Point{0, 100}, CG.Point{200, 100})
	testing.expect_value(t, ray_hit, body)
	testing.expect(t, world->bodyAlongRayStart(CG.Point{0, 200}, CG.Point{200, 200}) == nil)
}

@(test)
test_input_scene_responder_dispatch_and_clear :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	State :: struct {
		key_calls:   int,
		mouse_calls: int,
		last_code:   u16,
		last_scene:  ^Scene,
	}
	state := State{}

	handler := OdinInputHandler {
		keyDown = proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event) {
			s := (^State)(self.user_data)
			s.key_calls += 1
			s.last_scene = scene
			if event != nil {
				s.last_code = u16(event->keyCode())
			}
		},
		mouseDown = proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event) {
			_ = event
			s := (^State)(self.user_data)
			s.mouse_calls += 1
			s.last_scene = scene
		},
		user_data = &state,
	}

	scene := Scene_allocInputScene(CG.Size{400, 300})
	defer scene->release()
	testing.expect(t, scene->acceptsFirstResponder())

	{
		NS.scoped_autoreleasepool()
		scene->setOdinInputHandler(&handler)
	}
	testing.expect_value(t, scene->odinInputHandler(), &handler)

	key_ev := NS.Event.keyEventWithType(
		.KeyDown,
		CG.Point{0, 0},
		{.Shift},
		NS.TimeInterval(0),
		0,
		nil,
		NS.AT(" "),
		NS.AT(" "),
		false,
		0x31,
	)
	mouse_ev := NS.Event.mouseEventWithType(
		.LeftMouseDown,
		CG.Point{50, 60},
		{},
		NS.TimeInterval(0),
		0,
		nil,
		0,
		1,
		1.0,
	)

	scene->keyDown(key_ev)
	scene->mouseDown(mouse_ev)

	testing.expect_value(t, state.key_calls, 1)
	testing.expect_value(t, state.mouse_calls, 1)
	testing.expect_value(t, state.last_code, u16(0x31))
	testing.expect_value(t, state.last_scene, scene)

	scene->setOdinInputHandler(nil)
	testing.expect(t, scene->odinInputHandler() == nil)
	scene->keyDown(key_ev)
	testing.expect_value(t, state.key_calls, 1)
}

@(test)
test_audio_and_video_nodes_with_scene :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	scene := Scene.alloc()->initWithSize(CG.Size{400, 300})
	defer scene->release()

	audio := AudioNode.alloc()->initWithAVAudioNode(nil)
	defer audio->release()
	audio->setAutoplayLooped(false)
	audio->setPositional(true)
	scene->addChild(audio)

	listener := Node.alloc()->init()
	defer listener->release()
	scene->addChild(listener)
	scene->setListener(listener)
	testing.expect_value(t, scene->listener(), listener)
	testing.expect(t, scene->audioEngine() != nil)

	player := AV.Player.alloc()->init()
	defer player->release()
	video := VideoNode.alloc()->initWithAVPlayer(player)
	defer video->release()
	video->setSize(CG.Size{320, 180})
	video->pause()
	testing.expect_value(t, video->size(), CG.Size{320, 180})
}

@(test)
test_shader_uniforms_and_attributes_simd_abi :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	u_v2 := Uniform.uniformWithName_vectorFloat2(NS.AT("u_v2"), vector_float2{1.5, -2.25})
	v2 := u_v2->vectorFloat2Value()
	testing.expect(t, math.abs(f64(simd.extract(v2, 0)) - 1.5) < 1e-5)
	testing.expect(t, math.abs(f64(simd.extract(v2, 1)) - (-2.25)) < 1e-5)

	u_v3 := Uniform.uniformWithName_vectorFloat3(NS.AT("u_v3"), vector_float3{1.0, 2.0, 3.0, 0.0})
	v3 := u_v3->vectorFloat3Value()
	testing.expect(t, math.abs(f64(simd.extract(v3, 0)) - 1.0) < 1e-5)
	testing.expect(t, math.abs(f64(simd.extract(v3, 1)) - 2.0) < 1e-5)
	testing.expect(t, math.abs(f64(simd.extract(v3, 2)) - 3.0) < 1e-5)

	mat := matrix_float4x4 {
		columns = {
			vector_float4{1, 0, 0, 0},
			vector_float4{0, 2, 0, 0},
			vector_float4{0, 0, 3, 0},
			vector_float4{4, 5, 6, 1},
		},
	}
	u_m4 := Uniform.uniformWithName_matrixFloat4x4(NS.AT("u_m4"), mat)
	got_m4 := u_m4->matrixFloat4x4Value()
	testing.expect(t, math.abs(f64(simd.extract(got_m4.columns[1], 1)) - 2.0) < 1e-5)
	testing.expect(t, math.abs(f64(simd.extract(got_m4.columns[3], 2)) - 6.0) < 1e-5)

	shader := Shader.shaderWithSource(NS.AT("void main() { gl_FragColor = SKDefaultShading(); }"))
	shader->addUniform(u_v2)
	testing.expect_value(t, shader->uniformNamed(NS.AT("u_v2")), u_v2)
	shader->removeUniformNamed(NS.AT("u_v2"))
	testing.expect(t, shader->uniformNamed(NS.AT("u_v2")) == nil)

	sprite := SpriteNode.alloc()->initWithColor(NS.Color.whiteColor(), CG.Size{32, 32})
	defer sprite->release()
	attr_val := AttributeValue.valueWithVectorFloat4(vector_float4{0.2, 0.4, 0.6, 0.8})
	sprite->setValue(attr_val, NS.AT("a_tint"))
	got_attr := sprite->valueForAttributeNamed(NS.AT("a_tint"))
	testing.expect(t, got_attr != nil)
	v4 := got_attr->vectorFloat4Value()
	testing.expect(t, math.abs(f64(simd.extract(v4, 2)) - 0.6) < 1e-5)
}

@(test)
test_warp_geometry_grid_vertex_roundtrip_and_replace :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	base := WarpGeometryGrid.gridWithColumns(2, 2)
	testing.expect_value(t, base->vertexCount(), NS.Integer(9))

	dest := [9]vector_float2 {
		{0.0, 0.0},
		{0.5, 0.0},
		{1.0, 0.0},
		{0.0, 0.5},
		{0.6, 0.4},
		{1.0, 0.5},
		{0.0, 1.0},
		{0.5, 1.0},
		{1.0, 1.0},
	}
	warped := base->gridByReplacingDestPositions(raw_data(dest[:]))
	center := warped->destPositionAtIndex(4)
	testing.expect(t, math.abs(f64(simd.extract(center, 0)) - 0.6) < 1e-5)
	testing.expect(t, math.abs(f64(simd.extract(center, 1)) - 0.4) < 1e-5)
}

@(test)
test_transform_node_simd_euler_and_quaternion_abi :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	tn := TransformNode.alloc()->init()
	defer tn->release()

	tn->setEulerAngles(vector_float3{0.25, -0.5, 0.75, 0.0})
	e := tn->eulerAngles()
	testing.expect(t, math.abs(f64(simd.extract(e, 0)) - 0.25) < 1e-4)
	testing.expect(t, math.abs(f64(simd.extract(e, 1)) - (-0.5)) < 1e-4)
	testing.expect(t, math.abs(f64(simd.extract(e, 2)) - 0.75) < 1e-4)

	tn->setQuaternion(simd_quatf{vector = vector_float4{0, 0, 0, 1}})
	q := tn->quaternion()
	testing.expect(t, math.abs(f64(simd.extract(q.vector, 3)) - 1.0) < 1e-4)
}

SKADI_REQUIRE_METAL :: #config(SKADI_REQUIRE_METAL, false)

@(private = "file")
test_metal_device :: proc(t: ^testing.T) -> (device: ^MTL.Device, ok: bool) {
	device = MTL.CreateSystemDefaultDevice()
	if device == nil {
		when SKADI_REQUIRE_METAL {
			testing.fail_now(t, "Metal device unavailable (SKADI_REQUIRE_METAL=true)")
		}
		log.warn("SKIP: Metal device unavailable in this environment")
		return nil, false
	}
	return device, true
}

@(test)
test_renderer_drives_scene_update_offscreen :: proc(t: ^testing.T) {
	NS.scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	State :: struct {
		ticks:     int,
		last_time: f64,
	}
	state := State{}
	del := OdinSceneDelegate {
		update = proc "c" (
			self: ^OdinSceneDelegate,
			current_time: NS.TimeInterval,
			scene: ^Scene,
		) {
			_ = scene
			s := (^State)(self.user_data)
			s.ticks += 1
			s.last_time = f64(current_time)
		},
		user_data = &state,
	}

	scene := Scene.alloc()->initWithSize(CG.Size{320, 240})
	defer scene->release()
	scene->setOdinDelegate(&del)

	renderer := Renderer.rendererWithDevice(device)
	testing.expect(t, renderer != nil)
	renderer->setScene(scene)
	renderer->updateAtTime(NS.TimeInterval(1.0))
	renderer->updateAtTime(NS.TimeInterval(1.5))

	testing.expect(t, state.ticks >= 1)
	testing.expect(t, math.abs(state.last_time - 1.5) < 1e-5)
}

@(test)
test_concurrent_delegate_and_input_class_registration :: proc(t: ^testing.T) {
	NUM_THREADS :: 8
	Shared :: struct {
		barrier: sync.Barrier,
		ok:      [NUM_THREADS]bool,
	}
	shared := Shared{}
	sync.barrier_init(&shared.barrier, NUM_THREADS)

	worker :: proc(th: ^thread.Thread) {
		NS.scoped_autoreleasepool()
		sh := (^Shared)(th.data)
		idx := th.user_index
		sync.barrier_wait(&sh.barrier)

		scene := Scene_allocInputScene(CG.Size{100, 100})
		defer scene->release()
		s_del := OdinSceneDelegate{}
		i_h := OdinInputHandler{}
		p_del := OdinPhysicsContactDelegate{}

		scene->setOdinDelegate(&s_del)
		scene->setOdinInputHandler(&i_h)
		scene->physicsWorld()->setOdinContactDelegate(&p_del)

		sh.ok[idx] =
			scene->odinDelegate() == &s_del &&
			scene->odinInputHandler() == &i_h &&
			scene->physicsWorld()->odinContactDelegate() == &p_del

		scene->setOdinDelegate(nil)
		scene->setOdinInputHandler(nil)
		scene->physicsWorld()->setOdinContactDelegate(nil)
	}

	threads: [NUM_THREADS]^thread.Thread
	for i in 0 ..< NUM_THREADS {
		threads[i] = thread.create(worker)
		threads[i].data = &shared
		threads[i].user_index = i
		thread.start(threads[i])
	}
	for th in threads {
		thread.join(th)
		thread.destroy(th)
	}
	for ok in shared.ok {
		testing.expect(t, ok)
	}
}

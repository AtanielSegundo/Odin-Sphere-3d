package main

import "core:fmt"
import "core:math"
import rl "vendor:raylib"

// --- Constants ---
WINDOW_HEIGHT    :: 800
WINDOW_WIDTH     :: 800
TARGET_FPS       :: 60
BACKGROUND_COLOR :: rl.Color{0x22, 0x22, 0x22, 0xFF}

FOCAL_LENGTH:f32 = 1000.0;

// --- Main ---
main :: proc() {
    rl.SetTraceLogLevel(.WARNING)
    rl.SetConfigFlags({.WINDOW_RESIZABLE})
    rl.InitWindow(WINDOW_WIDTH, WINDOW_HEIGHT, "3D SPHERE - ARRAY FIX")
    rl.SetTargetFPS(TARGET_FPS)
    defer rl.CloseWindow() 

    base_model := clanker_create_sphere(32, 400.0)

    // State
    ang_x    : f32 = 0.0
    ang_y    : f32 = 0.0
    ang_z    : f32 = 0.0
    z_offset : f32 = 1000.0

    for !rl.WindowShouldClose() {
        
        if rl.IsMouseButtonDown(.LEFT) {
            delta := rl.GetMouseDelta()
            
            c := math.cos(-ang_z)
            s := math.sin(-ang_z)
            
            dx_rotated := delta.x * c - delta.y * s
            dy_rotated := delta.x * s + delta.y * c
            
            ang_y += dx_rotated * 0.01 
            ang_x += dy_rotated * 0.01 
        }

        if rl.IsMouseButtonDown(.RIGHT) {
            delta := rl.GetMouseDelta()
            ang_z += (delta.x + delta.y) * 0.005 
        }

        #partial switch(rl.GetKeyPressed()){
            case .R: {
                ang_x, ang_y, ang_z = 0.0, 0.0, 0.0;
                FOCAL_LENGTH = 1000.0;
            }   
            case .UP: {
                FOCAL_LENGTH += 100.0;
            }
            case .DOWN:{
                FOCAL_LENGTH -= 100.0;
            }
        }

        wheel := rl.GetMouseWheelMove()
        if wheel != 0 {
            z_offset -= wheel * 100.0
            if z_offset < 100.0 do z_offset = 100.0
        }

        world_shape := base_model 

        transform_surface(&world_shape, ang_x, ang_y, ang_z, rl.Vector3{0, 0, z_offset})

        projected_shape := project_surface(world_shape)

        rl.BeginDrawing()
            rl.ClearBackground(BACKGROUND_COLOR)
            
            draw_projected_surface(&projected_shape, rl.WHITE, rl.SKYBLUE, 4.0)
            
            rl.DrawFPS(10, 10)
            rl.DrawText("Left Click: Rotate | Right Click: Roll | Scroll: Zoom", 10, 30, 20, rl.GRAY)

        rl.EndDrawing()
    }
}

// --- Structs ---

ParametricSurface :: struct($V: int, $E: int) {
    points: [V]rl.Vector3,
    edges:  [E]u32,   
}

ParametricSurfaceProjected :: struct($V: int, $E: int) {
    points: [V]rl.Vector2,
    edges:  [E]u32,   
}

// --- Generators ---

// Generates a UV Sphere
// N = Lat/Lon subdivisions
// Vertices = 2 Poles + (N-1) Rings * N Segments
// Edges = Vertical Lines + Horizontal Lines
clanker_create_sphere :: proc($N: int, radius: f32) -> (res: ParametricSurface(2 + (N-1)*N, 2*(2*N*N - N))) {
    
    v_idx := 0
    
    // 1. Generate Vertices
    
    // Top Pole (Index 0)
    res.points[v_idx] = rl.Vector3{0, 0, radius}
    v_idx += 1
    
    // Rings
    for i in 1..<N {
        phi := f32(i) * (math.PI / f32(N)) // Latitude angle (0 to PI)
        ring_r := radius * math.sin(phi)
        ring_z := radius * math.cos(phi)
        
        for j in 0..<N {
            theta := f32(j) * (2.0 * math.PI / f32(N)) // Longitude angle (0 to 2PI)
            
            x := ring_r * math.cos(theta)
            y := ring_r * math.sin(theta)
            
            res.points[v_idx] = rl.Vector3{x, y, ring_z}
            v_idx += 1
        }
    }
    
    // Bottom Pole (Index Last)
    res.points[v_idx] = rl.Vector3{0, 0, -radius}
    
    // 2. Generate Edges
    e_idx := 0
    
    // Helper to add an edge
    add_edge :: proc(arr: ^[2*(2*N*N - N)]u32, idx: ^int, start, end: int) {
        arr[idx^] = u32(start)
        arr[idx^ + 1] = u32(end)
        idx^ += 2
    }

    // Connect Top Pole (0) to first ring (indices 1 to N)
    for j in 0..<N {
        add_edge(&res.edges, &e_idx, 0, 1 + j)
    }
    
    // Connect Rings (Vertical + Horizontal)
    for i in 0..<(N-2) {
        start_of_ring := 1 + i * N
        next_ring     := start_of_ring + N
        
        for j in 0..<N {
            curr := start_of_ring + j
            next_seg := start_of_ring + ((j + 1) % N)
            below := next_ring + j
            
            // Horizontal Line (Ring)
            add_edge(&res.edges, &e_idx, curr, next_seg)
            
            // Vertical Line (Down)
            add_edge(&res.edges, &e_idx, curr, below)
        }
    }
    
    // Connect Bottom Ring to Bottom Pole
    last_ring_start := 1 + (N-2) * N
    bottom_pole_idx := v_idx // Points to the last vertex we added
    
    for j in 0..<N {
        curr := last_ring_start + j
        
        // Add horizontal line for the last ring too
        next_seg := last_ring_start + ((j + 1) % N)
        add_edge(&res.edges, &e_idx, curr, next_seg)
        
        // Connect to bottom pole
        add_edge(&res.edges, &e_idx, curr, bottom_pole_idx)
    }

    return
}

// --- Projections & Transforms ---

project_ortho :: proc(pos: rl.Vector3) -> rl.Vector2 {
    if pos[2] == 0 { return rl.Vector2{-100, -100} }

    scale := FOCAL_LENGTH / pos[2]
    
    screen_x := f32(rl.GetScreenWidth())  / 2.0 + (pos[0] * scale)
    screen_y := f32(rl.GetScreenHeight()) / 2.0 - (pos[1] * scale) 
    
    return rl.Vector2{screen_x, screen_y}
}

project_surface :: proc(surface: ParametricSurface($V, $E)) -> ParametricSurfaceProjected(V, E) {
    res: ParametricSurfaceProjected(V, E)
    for i in 0..<V {
        res.points[i] = project_ortho(surface.points[i])
    }
    res.edges = surface.edges
    return res
}

transform_surface :: proc(surface: ^ParametricSurface($V, $E), 
                          rx, ry, rz: f32, 
                          translation: rl.Vector3) {
    
    cx, sx := math.cos(rx), math.sin(rx)
    cy, sy := math.cos(ry), math.sin(ry)
    cz, sz := math.cos(rz), math.sin(rz)

    for i in 0..<V {
        // [FIX] Strict Array Access
        x := surface.points[i][0]
        y := surface.points[i][1]
        z := surface.points[i][2]

        // Pitch (X-Axis)
        y1 := y * cx - z * sx
        z1 := y * sx + z * cx
        x1 := x

        // Yaw (Y-Axis)
        x2 := x1 * cy + z1 * sy
        z2 := -x1 * sy + z1 * cy
        y2 := y1

        // Roll (Z-Axis)
        x3 := x2 * cz - y2 * sz
        y3 := x2 * sz + y2 * cz
        z3 := z2

        surface.points[i] = rl.Vector3{
            x3 + translation[0],
            y3 + translation[1],
            z3 + translation[2],
        }
    }
}

draw_projected_surface :: proc(surface: ^ParametricSurfaceProjected($V, $E),
                               edge_color   : rl.Color = rl.WHITE,
                               point_color  : rl.Color = rl.SKYBLUE,
                               point_radius : f32      = 3.0) {
    
    for i := 0; i < E; i += 2 {
        idx_start := surface.edges[i]
        idx_end   := surface.edges[i+1]
        
        p1 := surface.points[idx_start]
        p2 := surface.points[idx_end]
        
        rl.DrawLineV(p1, p2, edge_color)
    }

    for p in surface.points {
        rl.DrawCircleV(p, point_radius, point_color)
    }
}
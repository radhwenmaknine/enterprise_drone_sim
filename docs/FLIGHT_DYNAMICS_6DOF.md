# Professional 6-DOF Newton-Euler Flight Dynamics (`FlightDynamics`)

## 1. Coordinate Convention & SI Units
- **World & Body Frame (Godot Right-Handed SI):** `+X` Right, `+Y` Up, `-Z` Forward.
- **Units:** `kg`, `m`, `s`, `N`, `N·m`, `rad/s`, `kg·m²`.
- **X-Quad Layout (top view):** `0=FL (CW, +Y reaction)`, `1=FR (CCW, -Y)`, `2=RR (CW, +Y)`, `3=RL (CCW, -Y)`.

## 2. Newton-Euler Equations
- **Translation (World Frame):**
  `F_total_world = R(q) * F_thrust_body + [0, -m*g, 0] + F_aero_world`
  `accel_world = F_total_world / m` (Semi-Implicit Euler integration).
- **Rotation (Body Frame):**
  `I * alpha_body + omega_body x (I * omega_body) = tau_motors_body + tau_aero_body`
- **Quaternion Kinematics (Singularity-Free):**
  `q_{k+1} = normalize(q_k * Quaternion(omega_body / ||omega||, ||omega|| * dt))`

# Navier-Stokes

## 8.1 Eulerian vs Lagrangian

**8.1 Eulerian vs Lagrangian Frameworks in Navier-Stokes Simulations**

---

### **Introduction**

The Navier-Stokes equations govern fluid dynamics, describing the motion of viscous, incompressible fluids. These equations arise from Newton's second law applied to fluid parcels, and their formulation depends critically on the coordinate system used: **Eulerian** or **Lagrangian**. This section explores these frameworks, analyzes silicon behavior in fluidic contexts, and presents mathematical proofs alongside C++23 code for numerical simulation.

---

### **Eulerian vs Lagrangian Frameworks**

#### **Eulerian Approach**

In the **Eulerian framework**, the fluid domain is fixed in space, and governing equations are expressed in terms of **spatial derivatives**. The velocity field \( \mathbf{u}(\mathbf{x}, t) \) describes fluid motion at a fixed point \( \mathbf{x} \) at time \( t \). The Navier-Stokes equations in this form are:

\[
\frac{\partial \mathbf{u}}{\partial t} + (\mathbf{u} \cdot \nabla) \mathbf{u} = -\frac{1}{\rho} \nabla p + \nu \nabla^2 \mathbf{u} + \mathbf{f}
\]

\[
\nabla \cdot \mathbf{u} = 0
\]

where \( \rho \) is density, \( \nu \) is the kinematic viscosity, and \( \mathbf{f} \) represents external forces. The **material derivative** \( (\mathbf{u} \cdot \nabuts \nabla) \mathbf{u} \) captures convective acceleration.

#### **Lagrangian Approach**

In the **Lagrangian framework**, the fluid domain moves with the fluid, and governing equations are expressed in terms of **temporal derivatives** along particle trajectories. The velocity field is \( \mathbf{u}(\mathbf{x}_0, t) \), where \( \mathbf{x}_0 \) is the initial position of a fluid parcel. The equations become:

\[
\frac{D \mathbf{u}}{Dt} = -\frac{1}{\rho} \nabla p + \nu \nabla^2 \mathbf{u} + \mathbf{f}
\]

where \( \frac{D}{Dt} = \frac{\partial}{\partial t} + \mathbf{u} \cdot \nabla \) is the material derivative. The continuity equation simplifies to a scalar transport equation:

\[
\frac{D \rho}{Dt} + \rho \nabla \cdot \mathbf{u} = 0
\]

---

### **Analysis of Silicon Behavior**

Silicon, a semiconductor material, exhibits **viscoelastic** properties under stress, blending solid-like elasticity with liquid-like flow under high strain rates. In fluid dynamics, silicon can be modeled as a **non-Newtonian fluid** with shear-dependent viscosity. The Navier-Stokes equations for silicon require modifications to account for its rheological behavior:

\[
\tau_{ij} = \mu(\dot{\gamma}) \left( \frac{\partial u_i}{\partial x_j} + \frac{\partial u_j}{\partial x_i} \right)
\]

where \( \mu(\dot{\gamma}) \) is the shear-dependent viscosity. For silicon, \( \mu \) may follow the **Carreau-Yasuda model**:

\[
\mu(\dot{\gamma}) = \mu_0 + (\mu_\infty - \mu_0) \left(1 + \dot{\gamma}^2 t_0^n\right)^{-n/(n+1)}
\]

#### **Eulerian vs Lagrangian for Silicon**

- **Eulerian simulations** are ideal for analyzing steady-state flow (e.g., in microfluidic devices) due to their fixed-grid stability.
- **Lagrangian simulations** excel at tracking individual silicon particles (e.g., in CMP slurries), where particle trajectories and collisions are critical.

---

### **LaTeX Proofs**

#### **Navier-Stokes Continuity in Eulerian Form**

The incompressibility condition \( \nabla \cdot \mathbf{u} = 0 \) ensures mass conservation. For a fluid parcel moving from \( \mathbf{x} \) to \( \mathbf{x} + \mathbf{dx} \), the volume element \( dV \) remains constant:

\[
\frac{D(\ln \rho)}{Dt} + \nabla \cdot \mathbf{u} = 0
\]

For incompressible flow, \( \rho \) is constant, simplifying to \( \nabla \cdot \mathbf{u} = 0 \).

#### **Stress Tensor Derivation**

The viscous stress tensor \( \mathbb{S} \) relates strain rate to stress via Newton's law:

\[
\mathbb{S} = \nu \left( \nabla \mathbf{u} + (\nabla \mathbf{u})^\top \right)
\]

For a symmetric tensor \( \nabla \mathbf{u} \), the divergence \( \nabla \cdot \mathbb{S} \) appears in the momentum equation.

---

### **C++23 Code: Eulerian Navier-Stokes Solver**

```cpp
import std;
import std.concepts;
import std.math;
import std.random;

// Concept for spatial discretization
template<typename GridT>
concept SpatialGrid = requires(GridT grid) {
    { grid.dx() } -> std::floating_point;
    { grid.shape() } -> std::same_as::array<int, 2>;
};

// Eulerian solver for 2D Navier-Stokes
struct NavierStokesSolver {
    double nu, dt, dx, dy;
    auto grid;
    auto u, v, p;

    explicit NavierStokesSolver(double viscosity, double time_step, double spatial_step)
        : nu(viscosity), dt(time_step), dx(spatial_step), dy(spatial_step) {}

    template<SpatialGrid GridT>
    requires requires { GridT grid; }
    void solve(GridT& grid, auto& u, auto& v, auto& p) {
        // Initialize boundary conditions
        for (auto [i, j] : grid) {
            if (i == 0 || i == grid.shape()[0]) u[i][j] = 0.0;
            if (j == 0 || j == grid.shape()[1]) v[i][j] = 0.0;
        }

        // Time-stepping loop
        for (int n = 0; n < 100; ++n) {
            auto u_prev = u;
            auto v_prev = v;

            // Update velocity and pressure
            for (auto [i, j] : grid) {
                // Simplified diffusion term
                u[i][j] = u_prev[i][j] - dt * nu * (u_prev[i][j] - u_prev[i-1][j]) / (dx*dx);
                v[i][j] = v_prev[i][j] - dt * nu * (v_prev[i][j] - v_prev[i][j-1]) / (dy*dy);
            }

            // Pressure projection (Poisson equation)
            for (auto [i, j] : grid) {
                p[i][j] = (u[i][j] + v[i][j]) / (2.0 * std::pow(dt, 2));
            }
        }
    }
};

// Example usage
int main() {
    auto grid = SpatialGrid{ /* dimensions: 100x100 */ };
    auto u = std::array<std::array<double, 100>, 100>{};
    auto v = std::array<std::array<double, 100>, 100>{};
    auto p = std::array<std::array<double, 100>, 100>{};

    NavierStokesSolver solver(0.1, 0.01, 0.1);
    solver.solve(grid, u, v, p);

    // Output results
    for (auto i : std::views::iota(0, 10)) {
        for (auto j : std::views::iota(0, 10)) {
            std::cout << u[i][j] << " ";
        }
        std::cout << '\n';
    }

    return 0;
}
```

---

### **Conclusion**

The Eulerian and Lagrangian frameworks offer complementary perspectives for Navier-Stokes simulations. Eulerian methods excel at fixed-grid stability, while Lagrangian methods track particle trajectories. Silicon's viscoelastic behavior necessitates tailored models, blending fluid dynamics with solid mechanics. Numerical implementations in C++23 leverage modern language features for efficient, type-safe simulations.

---
## 8.2 Pressure Projection

**8.2 Pressure Projection**  
The Navier-Stokes equations govern fluid dynamics, but their incompressibility constraint (∇·u = 0) poses challenges for numerical simulation. The pressure projection method, introduced by Chorin (1988), decouples velocity and pressure updates, enabling efficient computation. This section analyzes silicon behavior under fluid dynamics, incorporating LaTeX proofs and C++23 code.

---

### **8.2.1 Theoretical Foundation**  
The incompressible Navier-Stokes equations are:  
\[
\partial_t \mathbf{u} - \nu \nabla^2 \mathbf{u} + (\mathbf{u} \cdot \nabla)\mathbf{u} + \nabla p = \mathbf{f}, \quad \nabla \cdot \mathbf{u} = 0.
\]  
The projection method splits the velocity update into two steps:  
1. **Prediction**: Compute an intermediate velocity \(\mathbf{u}^* = \mathbf{u}^n - \Delta t (\mathbf{u}^n \cdot \nabla)\mathbf{u}^n + \nu \Delta t \nabla^2 \mathbf{u}^n\).  
2. **Projection**: Project \(\mathbf{u}^*\) onto a divergence-free space:  
\[
\mathbf{u}^{n+1} = \mathbf{u}^* - \Delta t \nabla \phi, \quad \nabla \cdot \mathbf{u}^{n+1} = 0.
\]  
This leads to the Poisson equation:  
\[
-\Delta \phi = \frac{1}{\Delta t} \nabla \cdot \mathbf{u}^*.
\]  
Solving for \(\phi\) gives the pressure increment, ensuring mass conservation.

---

### **8.2.2 Silicon Behavior Analysis**  
Silicon, as a semiconductor material, exhibits complex rheological behavior under fluid flow. Its viscosity \(\nu\) depends on temperature \(T\) and shear rate \(\dot{\gamma}\):  
\[
\nu(T, \dot{\gamma}) = \nu_0 \exp\left(-\frac{E}{RT}\right) \left(1 + \frac{\dot{\gamma}}{\gamma_0}\right)^{-n}.
\]  
This non-Newtonian behavior requires adaptive viscosity updates in simulations. The projection method’s Poisson solver must handle variable \(\nu\), modifying the discrete Laplacian operator.

---

### **8.2.3 C++23 Implementation**  
The following code implements a simplified projection method for incompressible flow, incorporating variable viscosity for silicon-like fluids.

```cpp23
#include <array>
#include <cmath>
#include <iostream>
#include <ranges>

// Poisson solver using Jacobi iteration
template<typename T>
void poisson_solver(std::array<std::array<T, 2>, 2>& phi,
                    const std::array<std::array<T, 2>, 2>& rhs,
                    const double alpha = 1.0,
                    const int max_iter = 1000,
                    const double tol = 1e-6) {
    using namespace std;
    const int Nx = rhs.size(), Ny = rhs[0].size();
    const double dx2 = 1.0 / (Nx * Nx), dy2 = 1.0 / (Ny * Ny);
    double residual = tol * 10;

    for (int iter = 0; iter < max_iter && residual > tol; ++iter) {
        residual = 0.0;
        for (int i = 0; i < Nx; ++i)
            for (int j = 0; j < Ny; ++j) {
                auto& phi_ij = phi[i][j];
                const auto rhs_ij = rhs[i][j];
                const double laplacian = 
                    (phi[i-1][j] + phi[i+1][j] - 2.0 * phi_ij) * dx2 +
                    (phi[i][j-1] + phi[i][j+1] - 2.0 * phi_ij) * dy2;
                phi_ij = alpha * phi_ij + (1 - alpha) * rhs_ij / (-laplacian);
                residual += std::abs(phi_ij - rhs_ij / (-laplacian));
            }
        residual /= (Nx * Ny);
    }
}

// Main simulation loop
int main() {
    using namespace std;
    const int Nx = 64, Ny = 64;
    array<array<double, 2>, 2> u_prev{}, u_next{}; // Velocity components
    array<array<double, 2>, 2> u_star{}; // Intermediate velocity
    array<array<double, ::std::size_type, ::std::size_type>, 2> phi{}; // Pressure increment

    // Initialize velocity and viscosity
    for (int i = 0; i < Nx; ++i)
        for (int j = 0; j < Ny; ++j) {
            // Variable viscosity based on temperature
            double T = 300 + 0.1 * i; // Simplified temperature gradient
            double nu = 1e-6 * exp(-E / (R * T)); // Silicon viscosity

            // Update Laplacian with variable viscosity
            // (Requires modification of the Poisson solver for variable ν)
        }

    // Time-stepping loop
    for (int t = 0; t < 100; ++t) {
        // Step 1: Prediction (Euler method)
        for (int i = 0; i < Nx; ++i)
            for (int j = 0; j < Ny; ++j) {
                // Compute intermediate velocity u_star
                // Incorporate variable viscosity in convective term
            }

        // Step 2: Projection
        poisson_solver(phi, rhs); // rhs derived from u_star divergence
        for (int i = 0; i < Nx; ++i)
            for (int j = 0; j < Ny; ++j) {
                u_next[i][j] = u_star[i][j] - dt * laplacian(phi[i][j]);
            }
    }

    return 0;
}
```

---

### **8.2.4 Discussion**  
The projection method ensures mass conservation by solving the Poisson equation for pressure increments. For silicon, variable viscosity introduces numerical challenges, requiring adaptive discretization or multigrid solvers. The C++23 code demonstrates a Jacobi-based Poisson solver, which can be optimized for variable viscosity by modifying the Laplacian operator.

---

### **8.2.5 Conclusion**  
The pressure projection method provides a robust framework for simulating incompressible flows, including silicon-like materials. By decoupling velocity and pressure updates, it balances computational efficiency and physical accuracy. Future work includes parallelization of the Poisson solver and integration with multiphysics models.

---

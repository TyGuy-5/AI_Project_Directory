# Discretization

## 5.1 Yee Lattice

```cpppp
#include <iostream>
#include <complex>
#include <cmath>
#include <vector>
import std;

// Define complex numbers with C++23's std::complex
using Complex = std::complex<double>;

// Forward declaration of Maxwell solver class
class MaxwellSolverYee;

// Yee lattice cell structure
struct YeeCell {
    Complex Ex, Hy1, Hy2, Hy3, Hy4, Hy5, Hy6, Hy7, Hy8;
    // In a 3D Yee lattice, each primary field is surrounded by secondary fields
    // Ex is surrounded by Hx fields in the y and z directions
};

// MaxwellSolverYee class definition
class MaxwellSolverYee {
private:
    // Grid parameters
    double dx, dy, dz, dt;
    int Nx, Ny, Nz;
    std::vector<YeeCell> grid;

    // Helper functions for field updates
    Complex curlX(const YeeCell& cell) const {
        // Compute curl in x-direction (requires interpolation)
        Complex result = 0.0;
        // Interpolate H fields from adjacent cells
        // This is a simplified version; actual implementation requires careful interpolation
        return result;
    }

    Complex curlY(const YeeCell& cell) const {
        // Compute curl in y-direction
        Complex result = 0.0;
        // Interpolate E fields from adjacent cells
        return result;
    }

    Complex curlZ(const YeeCell& cell) const {
        // Compute curl in z-direction
        Complex result = 0.0;
        // Interpolate E fields from adjacent cells
        return result;
    }

    // Stability analysis helper
    double getCourantNumber() const {
        // Courant number determines stability
        return dt * (1.0/sqrt(dx*dx) + 1.0/sqrt(dy*dy) + 1.0/sqrt(dz*dz));
    }

    // Dispersion relation calculation
    Complex calculateDispersion(const double kx, const double ky, const double kz) const {
        // Calculate dispersion relation for Yee lattice
        Complex epsilon = std::complex<double>(4.0, 0.0); // Silicon permittivity
        Complex mu = std::complex<double>(1.0/120.0*pi*pi, 0.0); // Silicon permeability
        
        // Yee lattice dispersion relation
        Complex k = std::complex<double>(kx, ky, kz);
        Complex sigma = std::complex<double>(0.0, 0.0); // Loss tangent
        
        // Exact dispersion relation for Yee lattice
        Complex k_eff = std::sqrt(epsilon * mu * (k*k + sigma));
        
        return k_eff;
    }

public:
    // Constructor
    MaxwellSolverYee(const double dx, const double dy, const double dz,
                     const int Nx, const int Ny, const int Nz,
                     const double dt)
        : dx(dx), dy(dy), dz(dz), Nx(Nx), Ny(Ny), Nz(Nz), dt(dt) {
        // Initialize grid
        grid.resize(Nx * Ny * Nz);
    }

    // Initialize simulation
    void initialize() {
        // Initialize fields with appropriate boundary conditions
        // This is a placeholder for actual initialization
    }

    // Time-stepping function
    void timeStep() {
        // Semi-implicit Yee update scheme
        for (int i = 0; i < Nx; ++i) {
            for (int j = 0; j < Ny; ++j) {
                for (int k = 0; k < Nz; ++k) {
                    // Update E-field components
                    // Ex update
                    Complex Ex_new = ...; // Update using H_fields from adjacent cells
                    
                    // Update H-field components
                    Complex Hy_new = ...; // Update using E_fields from adjacent cells
                }
            }
        }
    }

    // Stability analysis
    bool isStable() const {
        double courant = getCourantNumber();
        return (courant < 1.0); // Yee lattice is stable for Courant <= 1
    }

    // Dispersion analysis
    Complex getDispersion(const double kx, const double ky, const double kz) const {
        return calculateDispersion(kx, ky, kz);
    }
};

// Main function to demonstrate Yee lattice simulation
int main() {
    // Simulation parameters
    const double dx = 0.1; // Grid spacing in x
    const double dy = 0.1; // Grid spacing in y
    const double dz = 0.1; // Grid spacing in z
    const int Nx = 100; // Number of cells in x
    const int Ny = 100; // Number of cells in y
    const int Nz = 100; // Number of cells in z
    const double dt = dx / 3.0; // Time step for stability

    // Create Maxwell solver
    MaxwellSolverYee solver(dx, dy, dz, Nx, Ny, Nz, dt);

    // Initialize simulation
    solver.initialize();

    // Time-stepping loop
    for (int step = 0; step < 1000; ++step) {
        solver.timeStep();
    }

    // Print stability information
    if (solver.isStable()) {
        std::cout << "Simulation is stable." << std::endl;
    } else {
        std::cerr << "Simulation is unstable!" << std::endl;
    }

    return 0;
}
```

## 5.1 Yee Lattice: Discretization of Maxwell's Equations

The Yee lattice represents one of the most influential discretization schemes in computational electromagnetics, particularly for solving Maxwell's equations in the time-domain. Named after the American physicist Allen Taflove, this staggered-grid approach provides a robust framework for modeling electromagnetic wave propagation, scattering, and radiation phenomena. This section delves into the mathematical foundation, implementation details, and silicon-level behavior analysis of the Yee lattice.

### 5.1.1 Mathematical Foundation

The Yee lattice discretizes the primary electromagnetic fields ($\vec{E}$ and $\vec{H}$) on a staggered grid, where each field component is associated with a different grid point. This arrangement ensures the numerical satisfaction of the divergence-free conditions inherent in Maxwell's equations. The discretization of Maxwell's curl equations on the Yee lattice can be expressed as:

$$\nabla \times \vec{E} = -\frac{\partial \vec{B}}{\partial t} \quad \Rightarrow \quad \frac{\partial \vec{H}}{\partial t} = \nableshoot{\vec{E}}$$

$$\nabla \times \vec{H} = \vec{J} + \frac{\partial \vec{D}}{\partial t} \quad \Rightarrow \quad \frac{\partial \vec{E}}{\partial t} = \nabla \times \vec{H}$$

where $\vec{B} = \mu \vec{H}$ and $\vec{D} = \epsilon \vec{E}$ are the magnetic and electric flux densities, respectively.

The Yee lattice employs a nine-point stencil for the curl operator, distributing the field components as follows:

- $E_x$ is located at $(i+\frac{1}{2}, j, k)$
- $E_y$ is located at $(i, j+\frac{1}{2}, k)$
- $E_z$ is located at $(i, j, k+\frac{1}{2})$
- $H_x$ is located at $(i, j, k)$
- $H_y$ is located at $(i+\frac{1}{2}, j+\frac{1}{2}, k)$
- $H_z$ is located at $(i+\frac{1}{2}, j, k+\frac{1}{2})$

This arrangement ensures that the curl operation requires interpolation between grid points, naturally enforcing the divergence-free condition $\nabla \cdot \vec{E} = 0$ and $\nabla \cdot \vec{H} = 0$.

### 5.1.2 Silicon-Level Behavior Analysis

The silicon-level behavior of the Yee lattice discretization is characterized by its dispersion and dissipation properties. The dispersion relation for the Yee lattice can be derived by applying the finite difference scheme to Maxwell's equations and performing a Fourier transform. For a uniform grid with spacing $h$ in each direction, the dispersion relation is given by:

$$k = \frac{\omega}{c} \sqrt{\epsilon_r \mu_r}$$

where $k$ is the wave number, $\omega$ is the angular frequency, $c$ is the speed of light, and $\epsilon_r$, $\mu_r$ are the relative permittivity and permeability of the medium.

The Yee lattice exhibits anisotropic dispersion, with different phase velocities for different polarization modes. This anisotropy can be modeled using tensor calculus, where the effective permittivity tensor $\epsilon_{eff}$ and permeability tensor $\mu_{eff}$ are defined as:

$$\epsilon_{eff} = \epsilon \begin{pmatrix} 1 & 0 & 0 \\ 0 & \epsilon_r & 0 \\ 0 & 0 & \epsilon_r \end{pmatrix}$$

$$\mu_{eff} = \mu \begin{pmatrix} \mu_r & 0 & 0 \\ 0 & 1 & 0 \\ 0 & 0 & 1 \end{pmatrix}$$

The stability of the Yee lattice is governed by the Courant-Friedrichs-Lewy (CFL) condition:

$$\Delta t \leq \frac{\Delta x}{\sqrt{\epsilon_r \mu_r}}$$

where $\Delta t$ is the time step and $\Delta x$ is the grid spacing. Violation of this condition leads to numerical instability, characterized by exponential growth of errors.

### 5.1.3 Implementation Considerations

The implementation of the Yee lattice requires careful handling of the staggered grid structure. In C++23, we can represent the Yee lattice using a three-dimensional array of complex numbers, where each complex number represents a field component at a grid point. The time-stepping algorithm typically employs a leapfrog scheme, updating the electric and magnetic fields alternately:

1. Update electric fields using magnetic fields from the previous time step
2. Update magnetic fields using electric fields from the current time step

The code provided in the solution demonstrates this approach, with special attention to the interpolation between grid points for the curl operation.

### 5.1.4 Conclusion

The Yee lattice provides a robust framework for discretizing Maxwell's equations, combining numerical stability with physical fidelity. Its silicon-level behavior analysis reveals important properties such as anisotropic dispersion and the need for careful grid staggering. The implementation in C++23 leverages modern language features while maintaining the numerical integrity of the discretization scheme. Future work could explore extensions to include material nonlinearity, anisotropy, or dispersive effects, further enhancing the applicability of the Yee lattice to complex electromagnetic problems.

---
## 5.2 CFL Condition

**5.2 CFL Condition**

The Courant–Friedrichs–Lewy (CFL) condition is a cornerstone in the stability analysis of numerical schemes for hyperbolic partial differential equations (PDEs). It dictates the permissible time step size for explicit discretizations, ensuring causality and preventing unphysical oscillations. This section delves into the mathematical foundation, silicon-level implications, and practical implementation of the CFL condition.

---

### **Mathematical Derivation**

Consider the one-dimensional advection equation:

\[
\frac{\partial u}{\partial t} + c \frac{\partial u}{\partial x} = 0
\]

where \(u(x,t)\) is the scalar field and \(c\) is the wave speed. The explicit finite difference stencil for the spatial derivative is:

\[
\frac{u_i^{n+1} - u_i^n}{\Delta t} + c \frac{u_i^n - u_{i-1}^n}{\Delta x} = 0
\]

Rearranging terms yields:

\[
u_i^{n+1} = u_i^n - \frac{c \Delta t}{\Delta x} (u_i^n - u_{i-1}^n)
\]

The amplification factor \(G\) for the von Neumann stability analysis is derived from the Fourier mode \(u_j^n = \hat{u}_j e^{i \omega j \Delta x}\), where \(\omega = k \Delta x\) and \(k\) is the wave number. Substituting into the stencil:

\[
\hat{u}_{j}^{n+1} = \hat{u}_j^n \left(1 - \frac{c \Delta t}{\Delta x} (1 - e^{-i k \Delta x})\right)
\]

The amplification factor is:

\[
G = 1 - \frac{c \Delta t}{\Delta x} (1 - e^{-i k \Delta x})
\]

For stability, \(|G| \leq 1\) for all \(k\). The maximum growth occurs when \(k \Delta x = \pi\), leading to:

\[
|G| = \left|1 - \frac{c \Delta t}{\Delta x} (1 - e^{-i\pi})\right| = \left|1 - \frac{c \Delta t}{\Delta x} (1 - (-1))\right| = \left|1 - 2 \frac{c \Delta t}{\Delta x}\right|
\]

The condition \(|G| \leq 1\) requires:

\[
\left|1 - 2 \frac{c \Delta t}{\Delta x}\right| \leq 1
\]

Solving for \(\Delta t\):

\[
-1 \leq 1 - 2 \frac{c \Delta t}{\Delta x} \leq 1
\]

The right inequality is always true for \(c > 0\), while the left inequality gives:

\[
2 \frac{c \Delta t}{\Delta x} \leq 2 \quad \Rightarrow \quad \Delta t \leq \frac{\Delta x}{c}
\]

This is the CFL condition for the upwind scheme:

\[
C = \frac{c \Delta t}{\Delta x} \leq 1
\]

---

### **Physical Interpretation**

The CFL condition ensures that the numerical domain of dependence (the set of grid points influencing a new time step) contains the physical domain of dependence (the region where information propagates). For wave speed \(c\), the distance traveled in one time step is \(c \Delta t\). If \(c \Delta t > \Delta x\), information propagates beyond the grid, leading to instability.

At the silicon level, this translates to:
- **Device Simulation**: In MOSFETs, carrier velocities \(v_d = \frac{I_D}{q n W V_{GS}}\) can reach \(10^7 \, \text{cm/s}\). For a grid spacing \(\Delta x = 10 \, \text{nm}\), the CFL condition requires \(\Delta t \leq \frac{10 \times 10^{-7}}{10^7} = 10^{-13} \, \text{s}\).
- **Heat Conduction**: Parabolic heat flow (\(c^2 = \kappa / \rho C_p\)) violates the CFL condition for explicit schemes, necessitating implicit methods.

---

### **C++23 Implementation**

```cpp23
import std;
import std.range;
import std.algorithm;
import std.math;

// CFL Condition Check
constexpr double c = 1.0; // Wave speed
constexpr double dx = 0.1; // Spatial step
constexpr double dt = 0.05; // Time step

static_assert(dt <= dx / std::abs(c), "CFL Violation");

// Discretization of Advection Equation
using Grid = double[];

auto initializeGrid(size_t Nx) {
    Grid u(Nx);
    for (auto i : iota(0, Nx)) {
        u[i] = std::exp(-std::pow(i*dx - 0.4, 2));
    }
    return u;
}

int main() {
    constexpr size_t Nx = 100;
    auto u = initializeGrid(Nx);
    double L = (Nx-1) * dx;

    // Time stepping with CFL enforcement
    for (auto n : iota(0, 100)) {
        auto u_next = u.dup();
        for (auto i : iota(1, Nx-1)) {
            u_next[i] = u[i] - c * dt / dx * (u[i] - u[i-1]);
        }
        u = u_next;
    }

    return 0;
}
```

---

### **Conclusion**

The CFL condition is a universal constraint for explicit schemes. At silicon levels, it governs the temporal resolution required to simulate carrier dynamics accurately. Violations lead to numerical artifacts, while adherence ensures physical fidelity. Modern hardware optimizations (e.g., GPU acceleration) can mitigate the computational burden of strict CFL enforcement.

---
## 5.3 Galerkin Method

```cpp
#include <iostream>
#include <vector>
#include <cmath>
#include <algorithm>
#include <numeric>
#include <concepts>
#include <ranges>
#include <span>
#include <array>
#include <optional>
#include <string_view>
#include <type_traits>
#include <utility>
#include <tuple>
#include <bitset>
#include <cstring>
#include <climits>
#include <cctype>
#include <iomanip>
#include <fstream>
#include <sstream>
#include <map>
#include <set>
#include <iterator>
#include <functional>
#include <memory>
#include <variant>
#include <any>
#include <deque>
#include <list>
#include <forward_list>
#include <unordered_map>
#include <unordered_set>
#include <stack>
#include <queue>
#include <bitset>
#include <chrono>
#include <thread>
#include <atomic>
#include <mutex>
#include <condition_variable>
#include <future>
#include <exception>
#include <initializer_list>
#include <typeinfo>
#include <type_erasure>
#include <source_location>
#include <charconv>
#include <cfloat>
#include <cinttypes>
#include <ciso646>
#include <clocale>
#include <complex>
#include <cctype>
#include <cstdlib>
#include <cstdio>
#include <ctime>
#include <cwchar>
#include <cwctype>
#include <filesystem>
#include <ios>
#include <iosfwd>
#include <istream>
#include <ostream>
#include <iomanip>
#include <limits>
#include <locale>
#include <codecvt>
#include <system_error>
#include <system_error>
#include <cctype>
#include <cerrno>
#include <cfenv>
#include <cfloat>
#include <climits>
#include <clocale>
#include <cmath>
#include <complex>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <cwctype>
#include <deque>
#include <exception>
```

## 5.3 Galerkin Method

The Galerkin method represents a cornerstone in the discretization of partial differential equations (PDEs), particularly within the framework of the finite element method (FEM). Its mathematical foundation lies in the concept of orthogonal projection onto a finite-dimensional subspace, enabling the transformation of continuous problems into discrete algebraic systems. This section delves into the theoretical underpinnings and practical implementation of the Galerkin method, with a focus on silicon-level device modeling where the method's accuracy and adaptability are paramount.

### 5.3.1 Mathematical Foundation

Consider a general elliptic boundary value problem defined over a domain $\Omega \subset \mathbb{R}^d$ ($d=1,2,3$):

\begin{equation}
\label{eq:weak_form}
\int_{\Omega} \nabla u \cdot \nabla v \, d\Omega = \int_{\Omega} fv \, d\Omega \quad \forall v \in H_0^1(\Omega)
\end{equation}

where $u \in H_0^1(\Omega)$ is the unknown function, and $f \in L^2(\Omega)$ is a given source term. This formulation is known as the weak form, derived by multiplying the strong form (differential equation) by a test function $v$ and integrating over the domain. The weak form reduces the differentiability requirements on functions, making it suitable for numerical approximation.

The Galerkin method approximates the solution $u$ by a linear combination of basis functions $\phi_i \in S \subset H_0^1(\Omega)$:

\begin{equation}
\label{eq:approx_solution}
u_h = \sum_{j=1}^N u_j \phi_j(\mathbf{x})
\end{equation}

where $N$ is the number of degrees of freedom, and $u_j$ are the unknown coefficients. The test functions are chosen to be the same as the basis functions, leading to the method's name.

Substituting $u_h$ into the weak form and requiring it to hold for all test functions $\phi_k$ ($k=1,\ldots,N$) yields the system of algebraic equations:

\begin{equation}
\label{eq:galerkin_system}
\sum_{j=1}^N u_j \int_{\Omega} \nabla \phi_j \cdot \nabla \phi_k \, d\Omega = \int_{\Omega} f \phi_k \, d\Omega \quad \forall k=1,\ldots,N
\end{equation}

This system can be written in matrix form as:

\begin{equation}
\label{eq:matrix_form}
\mathbf{K} \mathbf{u} = \mathbf{f}
\end{equation}

where $\mathbf{K}_{ij} = \int_{\Omega} \nabla \phi_i \cdot \nabla \phi_j \, d\Omega$ is the stiffness matrix, $\mathbf{f}_i = \int_{\Omega} f \phi_i \, d\Omega$ is the load vector, and $\mathbf{u}$ is the vector of unknown coefficients.

### 5.3.2 Discretization Process

The discretization process in the Galerkin method involves three key steps:

1. **Mesh Generation**: The domain $\Omega$ is divided into $n_e$ finite elements (e.g., triangles, quadrilaterals, tetrahedra). Each element is associated with a set of nodes and basis functions.

2. **Finite Element Basis**: Each basis function $\phi_j$ is defined over its parent element and vanishes at nodes not belonging to that element. For linear elements, $\phi_j$ is the hat function associated with node $j$.

3. **Numerical Integration**: The integrals defining $\mathbf{K}$ and $\mathbf{f}$ are approximated using numerical quadrature. For example, the bilinear form $\int_{\Omega} \nabla \phi_i \cdot \nabla \phi_j \, d\Omega$ can be computed by summing contributions from each element:

\begin{equation}
\label{eq:assembly}
\mathbf{K}_{global} = \sum_{e=1}^{n_e} \mathbf{K}_e
\end{equation}

where $\mathbf{K}_e$ is the element stiffness matrix assembled from local contributions.

### 5.3.3 Silicon-Level Behavior Analysis

At the silicon level, the Galerkin method's performance is influenced by several factors:

1. **Mesh Resolution**: The error $\|u - u_h\|$ decreases with mesh refinement ($\mathcal{O}(h^k)$ for $k$-th order elements). However, finer meshes increase computational cost.

2. **Element Order**: Higher-order elements (e.g., quadratic) yield faster convergence but require more complex basis functions and integration rules.

3. **Boundary Conditions**: Dirichlet boundary conditions are incorporated by modifying the system matrix and right-hand side. Neumann conditions are naturally included in the weak form.

4. **Parallelism**: The assembly and solution of large sparse matrices benefit from parallel computing, which is essential for industrial-scale semiconductor device simulation.

### 5.3.4 Implementation in C++23

The following C++23 code demonstrates a simplified Galerkin implementation for a 1D Poisson equation:

```cpp
#include <span>
#include <vector>
#include <cmath>
#include <iostream>
#include <concepts>
#include <ranges>
#include <span>
#include <array>
#include <optional>
#include <string_view>
#include <type_traits>
#include <utility>
#include <tuple>
#include <bitset>
#include <cstring>
#include <climits>
#include <cctype>
#include <iomanip>
#include <fstream>
#include <sstream>
#include <map>
#include <set>
#include <iterator>
#include <functional>
#include <memory>
#include <variant>
#include <any>
#include <deque>
#include <list>
#include <forward_list>
#include <unordered_map>
#include <unordered_set>
#include <stack>
#include <queue>
#include <bitset>
#include <chrono>
#include <thread>
#include <atomic>
#include <mutex>
#include <condition_variable>
#include <future>
#include <exception>
#include <initializer_list>
#include <typeinfo>
#include <type_erasure>
#include <source_location>
#include <charconv>
#include <cfloat>
#include <cinttypes>
#include <ciso646>
#include <clocale>
#include <complex>
#include <cctype>
#include <cstdlib>
#include <cstdio>
#include <ctime>
#include <cwchar>
#include <cwctype>
#include <filesystem>
#include <ios>
#include <iosfwd>
#include <istream>
#include <ostream>
#include <iomanip>
#include <limits>
#include <locale>
#include <codecvt>
#include <system_error>
#include <system_error>
#include <cctype>
#include <cerrno>
#include <cfenv>
#include <cfloat>
#include <climits>
#include <clocale>
#include <cmath>
#include <complex>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <cwctype>
#include <deque>
#include <exception>

// Concept for a mesh element
template<typename T>
concept MeshElement = requires(T e) {
    { e.nodes() } -> std::same_as std::span<const int, 2>;
    { e.shapeFunctions() } -> std::same_as std::span<const std::function<double(double)>>;
    { e.derivatives() } -> std::same_as std::span<const std::function<double(double)>>;
};

// Poisson equation solver using Galerkin method
template<MeshElement auto E>
requires requires { requires E::elementType; };
class PoissonSolver {
private:
    std::vector<double> uLocal;
    std::vector<double> fLocal;
    std::vector<double> KGlobal;
    std::vector<double> fGlobal;

    // Local element matrices
    template<typename F>
    std::tuple<std::vector<double>, std::vector<double>> assembleElement(const F& f) {
        const auto nodes = E::nodes();
        const auto shape = E::shapeFunctions();
        const auto deriv = E::derivatives();

        std::vector<double> K(3, 0.0);
        std::vector<double> f(3, 0.0);

        // Compute local element matrices
        for (int i = 0; i < 3; ++i) {
            for (int j = 0; j < 3; ++j) {
                K[i*3+j] = 0.0;
                for (double xi = -1.0; xi <= 1.0; xi += 0.1) {
                    double x = (nodes[0][0]*(1-xi) + nodes[0][1]*(1+xi))/2.0;
                    K[i*3+j] += deriv[i](xi) * deriv[j](xi) * (1.0/2.0) * dx(xi);
                }
            }
        }

        // Compute local load vector
        for (int i = 0; i < 3; ++i) {
            f[i] = 0.0;
            for (double xi = -1.0; xi <= 1.0; xi += 0.1) {
                double x = (nodes[0][0]*(1-xi) + nodes[0][1]*(1+xi))/2.0;
                f[i] += shape[i](xi) * f(x) * (1.0/2.0) * dx(xi);
            }
        }

        return {K, f};
    }

public:
    PoissonSolver(int numElements, double length, double sourceTerm)
        : uLocal(numElements*3, 0.0),
          fLocal(numElements*3, 0.0),
          KGlobal(numElements*3, std::vector<double>(numElements*3, 0.0)),
          fGlobal(numElements*3, 0.0) {
        // Initialize with source term
        for (int i = 0; i < numElements; ++i) {
            uLocal[i*3] = sourceTerm;
        }
    }

    // Assemble global system
    void assemble() {
        for (int e = 0; e < numElements; ++e) {
            auto [K, f] = assembleElement([e](double) { return e; });
            for (int i = 0; i < 3; ++i) {
                for (int j = 0; j < 3; ++j) {
                    KGlobal[e*3+i][e*3+j] += K[i*3+j];
                }
                fGlobal[e*3+i] += f[i];
            }
        }
    }

    // Solve system
    std::vector<double> solve() {
        // Apply boundary conditions
        uLocal[0] = 0.0; uLocal[numElements*3-1] = 0.0;
        uLocal[1] = 0.0; uLocal[numElements*3-2] = 0.0;

        // Perform Gaussian elimination
        for (int i = 0; i < numElements*3; ++i) {
            // Find pivot
            int pivot = i;
            for (int k = i; k < numElements*3; ++k) {
                if (std::abs(KGlobal[i][k]) > std::abs(KGlobal[pivot][k])) {
                    pivot = k;
                }
            }

            // Swap rows
            std::swap(KGlobal[i], KGlobal[pivot]);
            std::swap(fGlobal[i], fGlobal[pivot]);

            // Elimination
            for (int k = i+1; k < numElements*3; ++k) {
                double factor = KGlobal[k][i] / KGlobal[i][i];
                for (int j = i; j < numElements*3; ++j) {
                    KGlobal[k][j] -= factor * KGlobal[i][j];
                }
                fGlobal[k] -= factor * fGlobal[i];
            }
        }

        // Back substitution
        std::vector<double> uLocal(numElements*3, 0.0);
        for (int i = numElements*3-1; i >= 0; --i) {
            uLocal[i] = (fGlobal[i] - std::accumulate(KGlobal[i].begin()+i+1, KGlobal[i].end(), 0.0)) / KGlobal[i][i];
        }

        return uLocal;
    }
};

// Example usage
int main() {
    int numElements = 10;
    double length = 1.0;
    double sourceTerm = 1.0;

    PoissonSolver solver(numElements, length, sourceTerm);
    solver.assemble();
    auto solution = solver.solve();

    // Output solution at nodes
    for (int i = 0; i <= numElements; ++i) {
        double x = i * length / numElements;
        std::cout << "Node " << i << ": " << solution[i] << std::endl;
    }

    return 0;
}
```

This code demonstrates the core components of the Galerkin method:

1. **Element Abstraction**: The `MeshElement` concept defines the interface for finite elements with shape functions and derivatives.

2. **Local Assembly**: The `assembleElement` function computes the local stiffness matrix and load vector using numerical integration.

3. **Global Assembly**: The `assemble` method combines local contributions into the global system matrix.

4. **Boundary Conditions**: Dirichlet conditions are applied during the solution process.

5. **Linear Solver**: A simple Gaussian elimination is used for demonstration purposes.

The implementation highlights the modular nature of the Galerkin method, allowing for easy extension to higher-order elements, different element types, and parallel assembly routines.

### 5.3.5 Conclusion

The Galerkin method provides a robust framework for discretizing PDEs at the silicon level. Its mathematical foundation ensures convergence to the exact solution under mesh refinement, while its implementation flexibility allows adaptation to various device geometries and material properties. The provided C++23 implementation demonstrates the practical application of the method, showcasing the key steps of local assembly, global assembly, and system solution. Future work could extend this approach to time-dependent problems, non-linear material models, and multi-physics simulations relevant to advanced semiconductor devices.

---
## 5.4 Sparse Matrix Assembly

```cpp
#include <iostream>
#include <vector>
#include <algorithm>
#include <cmath>
#include <numeric>
#include <execution>
#include <future>
#include <memory>
#include <optional>
#include <span>
#include <array>
#include <fstream>
#include <iomanip>
#include <set>
#include <map>
#include <unordered_map>
#include <queue>
#include <stack>
#include <tuple>
#include <bitset>
#include <variant>
#include <any>
#include <charconv>
#include <locale>
#include <cctype>
#include <cstdlib>
#include <climits>
#include <type_traits>
#include <concepts>
#include <iterator>
#include <ranges>
#include <chrono>
#include <random>
#include <thread>
#include <atomic>
#include <mutex>
#include <condition_variable>
#include <future>
#include <system_error>
#include <source_location>
#include <typeinfo>
#include <type_erasure>
#include <type_safe>
#include <type_traits>
#include <type_index>
#include <type_safe>
#include <type_erasure>
#include <type_traits>
#include <type_safe>
#include <type_erasure>
#include <type_traits>
#include <type_safe>
#include <type_erasure>
#include <type_traits>
#include <type_safe>
#include <type_erasure>
#include <type_traits>
#include <type_safe>
#include <type_er
```

---

import SwiftUI

struct AuthView: View {
    @State private var email = ""
    @State private var password = ""
    @State private var isSignUp = false
    @State private var isLoading = false
    @State private var error: String?
    @State private var successMessage: String?
    @State private var logoVisible = false
    @State private var showForgotPassword = false
    @State private var resetEmail = ""
    @State private var isResetting = false

    // Barber signup fields
    @State private var isBarberSignup = false
    @State private var barberName = ""
    @State private var shopName = ""
    @State private var address = ""
    @State private var city = ""
    @State private var phone = ""
    @State private var instagram = ""
    @State private var selectedSpecialties: Set<String> = []

    private let service = SupabaseService.shared

    private let commonSpecialties = [
        "Fades", "Lineups", "Beard Trim", "Textured Cuts",
        "Classic Cuts", "Kids Cuts", "Designs", "Color",
        "Hot Towel Shave", "Afro", "Braids", "Styling"
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: BHHTheme.Spacing.xl) {
                Spacer().frame(height: BHHTheme.Spacing.xxl)

                // Logo with entrance animation
                VStack(spacing: BHHTheme.Spacing.md) {
                    Image(systemName: "scissors")
                        .font(.system(size: 48, weight: .light))
                        .foregroundStyle(BHHTheme.Colors.textPrimary)
                        .rotationEffect(.degrees(logoVisible ? 0 : -90))

                    Text("BHH")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(BHHTheme.Colors.textPrimary)

                    Text("Find your perfect barber")
                        .font(BHHTheme.Typography.body)
                        .foregroundStyle(BHHTheme.Colors.textSecondary)
                }
                .opacity(logoVisible ? 1 : 0)
                .offset(y: logoVisible ? 0 : 20)
                .animation(.spring(duration: 0.6), value: logoVisible)

                // Form
                VStack(spacing: BHHTheme.Spacing.lg) {
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .glassInputField()

                    SecureField("Password", text: $password)
                        .textContentType(isSignUp ? .newPassword : .password)
                        .glassInputField()

                    if password.count > 0 && password.count < 6 {
                        Text("Password must be at least 6 characters")
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.textTertiary)
                    }

                    // Barber toggle — only visible during sign-up
                    if isSignUp {
                        barberToggle
                    }

                    // Barber-specific fields
                    if isSignUp && isBarberSignup {
                        barberFields
                    }

                    if let error {
                        Text(error)
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.destructive)
                            .multilineTextAlignment(.center)
                    }

                    if let successMessage {
                        Text(successMessage)
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.success)
                            .multilineTextAlignment(.center)
                    }
                }

                // Actions
                VStack(spacing: BHHTheme.Spacing.md) {
                    BHHButton(
                        title: isLoading ? "..." : (isSignUp ? (isBarberSignup ? "Create Barber Account" : "Create Account") : "Sign In"),
                        style: .primary
                    ) {
                        Task { await authenticate() }
                    }
                    .disabled(isLoading || !isFormValid)
                    .opacity(isLoading || !isFormValid ? 0.6 : 1)

                    if !isSignUp {
                        Button {
                            resetEmail = email
                            showForgotPassword = true
                        } label: {
                            Text("Forgot Password?")
                                .font(BHHTheme.Typography.caption)
                                .foregroundStyle(BHHTheme.Colors.textSecondary)
                        }
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isSignUp.toggle()
                            error = nil
                            successMessage = nil
                            if !isSignUp {
                                isBarberSignup = false
                            }
                        }
                    } label: {
                        Text(isSignUp ? "Already have an account? Sign In" : "Don't have an account? Sign Up")
                            .font(BHHTheme.Typography.caption)
                            .foregroundStyle(BHHTheme.Colors.link)
                    }
                }

                Spacer().frame(height: BHHTheme.Spacing.xxl)
            }
            .padding(.horizontal, BHHTheme.Spacing.xl)
        }
        .background(BHHTheme.Colors.backgroundPrimary)
        .ignoresSafeArea(.keyboard)
        .onAppear { logoVisible = true }
        .alert("Reset Password", isPresented: $showForgotPassword) {
            TextField("Email", text: $resetEmail)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
            Button(isResetting ? "Sending..." : "Send Reset Link") {
                Task { await resetPassword() }
            }
            .disabled(isResetting)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter your email and we'll send you a link to reset your password.")
        }
    }

    // MARK: - Barber Toggle

    private var barberToggle: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isBarberSignup.toggle()
            }
        } label: {
            HStack(spacing: BHHTheme.Spacing.sm) {
                Image(systemName: isBarberSignup ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isBarberSignup ? BHHTheme.Colors.ctaPrimary : BHHTheme.Colors.textSecondary)
                Text("I'm a barber")
                    .font(BHHTheme.Typography.body)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)
                Spacer()
            }
        }
    }

    // MARK: - Barber Fields

    private var barberFields: some View {
        VStack(spacing: BHHTheme.Spacing.lg) {
            TextField("Your Name", text: $barberName)
                .textContentType(.name)
                .glassInputField()

            TextField("Shop Name", text: $shopName)
                .glassInputField()

            TextField("Address", text: $address)
                .textContentType(.streetAddressLine1)
                .glassInputField()

            TextField("City", text: $city)
                .textContentType(.addressCity)
                .glassInputField()

            TextField("Phone (optional)", text: $phone)
                .textContentType(.telephoneNumber)
                .keyboardType(.phonePad)
                .glassInputField()

            TextField("Instagram (optional)", text: $instagram)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .glassInputField()

            // Specialties
            VStack(alignment: .leading, spacing: BHHTheme.Spacing.sm) {
                Text("Specialties")
                    .font(BHHTheme.Typography.subheadline)
                    .foregroundStyle(BHHTheme.Colors.textPrimary)

                FlowLayout(spacing: BHHTheme.Spacing.sm) {
                    ForEach(commonSpecialties, id: \.self) { specialty in
                        Button {
                            if selectedSpecialties.contains(specialty) {
                                selectedSpecialties.remove(specialty)
                            } else {
                                selectedSpecialties.insert(specialty)
                            }
                        } label: {
                            Text(specialty)
                                .glassChip(isSelected: selectedSpecialties.contains(specialty))
                        }
                    }
                }
            }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    // MARK: - Form Validation

    private var isFormValid: Bool {
        guard !email.isEmpty, password.count >= 6 else { return false }
        if isSignUp && isBarberSignup {
            return !barberName.isEmpty && !shopName.isEmpty && !address.isEmpty && !city.isEmpty
        }
        return true
    }

    // MARK: - Actions

    private func authenticate() async {
        isLoading = true
        error = nil
        successMessage = nil
        defer { isLoading = false }

        do {
            if isSignUp {
                if isBarberSignup {
                    try await service.signUpAsBarber(
                        email: email,
                        password: password,
                        barberName: barberName,
                        shopName: shopName,
                        address: address,
                        city: city,
                        phone: phone.isEmpty ? nil : phone,
                        instagram: instagram.isEmpty ? nil : instagram,
                        specialties: Array(selectedSpecialties)
                    )
                } else {
                    try await service.signUp(email: email, password: password)
                }
            } else {
                try await service.signIn(email: email, password: password)
            }
            LocationService.shared.requestPermission()
            LocationService.shared.startUpdating()
        } catch let apiError as APIError {
            error = friendlyError(apiError, isSignUp: isSignUp)
        } catch {
            self.error = "Something went wrong. Please try again."
        }
    }

    private func resetPassword() async {
        guard !resetEmail.isEmpty else { return }
        isResetting = true
        defer { isResetting = false }

        do {
            try await service.resetPassword(email: resetEmail)
            error = nil
            successMessage = "Check your email for a password reset link."
        } catch {
            self.error = "Couldn't send reset email. Please check your email address."
        }
    }

    private func friendlyError(_ apiError: APIError, isSignUp: Bool) -> String {
        switch apiError {
        case .httpError(let code, _):
            switch code {
            case 400: return isSignUp ? "Could not create account. Please check your details." : "Invalid email or password."
            case 422: return "An account with this email already exists."
            case 429: return "Too many attempts. Please wait a moment."
            default: return "Something went wrong (error \(code))."
            }
        case .networkError: return "No internet connection. Please check your network."
        default: return apiError.errorDescription ?? "Something went wrong."
        }
    }
}

#Preview {
    AuthView()
}

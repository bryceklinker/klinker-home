import SwiftUI

extension View {
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert("Something went wrong", isPresented: isPresentingError(message)) {} message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

func isPresentingError(_ message: Binding<String?>) -> Binding<Bool> {
    Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
}

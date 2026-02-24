// =============================================================================
// DEMO MODE — Payment disabled. Free plan selector for user registration.
// =============================================================================

import { Crown, Star } from "lucide-react";
import { useState } from "react";

export default function Step11Payment({ formData, setFormData }) {
  const [plan, setPlan] = useState(formData?.plan || "basic");

  const handleContinue = () => {
    // DEMO: No payment — just select plan and proceed
    const updatedData = {
      ...formData,
      plan,
      paymentDone: true, // Always true in demo
    };

    // Save to localStorage
    localStorage.setItem(
      "multiStepRegistration_form_v1",
      JSON.stringify(updatedData)
    );

    setFormData(updatedData);

    // Navigate to next step
    window.location.href = "/register/step/7";
  };

  return (
    <div className="max-w-lg mx-auto mt-10 bg-white p-8 rounded-xl shadow text-center">
      {/* Demo badge */}
      <div className="mb-4 inline-block px-3 py-1 bg-amber-100 text-amber-700 text-xs font-bold rounded-full">
        🎯 DEMO MODE — No Payment Required
      </div>

      <h2 className="text-xl font-bold mb-6">Choose Your Plan</h2>

      <div className="grid grid-cols-2 gap-4 mb-6">
        <div
          onClick={() => setPlan("basic")}
          className={`p-5 border-2 rounded-lg cursor-pointer transition-all ${
            plan === "basic"
              ? "border-rose-500 bg-rose-50 shadow-md"
              : "border-gray-200 hover:border-gray-300"
          }`}
        >
          <div className="flex justify-center mb-2">
            <Star size={28} className={plan === "basic" ? "text-rose-500" : "text-gray-400"} />
          </div>
          <h3 className="font-semibold text-gray-800">Basic</h3>
          <span className="inline-block mt-2 px-2 py-0.5 bg-green-100 text-green-700 text-xs rounded-full font-semibold">
            Free in Demo
          </span>
        </div>

        <div
          onClick={() => setPlan("premium")}
          className={`p-5 border-2 rounded-lg cursor-pointer transition-all ${
            plan === "premium"
              ? "border-amber-500 bg-amber-50 shadow-md"
              : "border-gray-200 hover:border-gray-300"
          }`}
        >
          <div className="flex justify-center mb-2">
            <Crown size={28} className={plan === "premium" ? "text-amber-500" : "text-gray-400"} />
          </div>
          <h3 className="font-semibold text-gray-800">Premium</h3>
          <span className="inline-block mt-2 px-2 py-0.5 bg-green-100 text-green-700 text-xs rounded-full font-semibold">
            Free in Demo
          </span>
        </div>
      </div>

      <button
        onClick={handleContinue}
        className="px-6 py-2.5 bg-gradient-to-r from-rose-500 to-rose-600 text-white rounded-lg shadow hover:from-rose-600 hover:to-rose-700 transition font-medium"
      >
        Continue →
      </button>
    </div>
  );
}

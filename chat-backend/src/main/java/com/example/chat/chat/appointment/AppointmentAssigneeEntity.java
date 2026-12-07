package com.example.chat.chat.appointment;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.IdClass;
import jakarta.persistence.Table;
import java.io.Serializable;
import java.util.Objects;

@Entity
@Table(name = "appointment_assignees")
@IdClass(AppointmentAssigneeEntity.Key.class)
public class AppointmentAssigneeEntity {

    @Id
    @Column(name = "appointment_id", nullable = false, length = 40)
    private String appointmentId;

    @Id
    @Column(name = "user_id", nullable = false, length = 40)
    private String userId;

    public AppointmentAssigneeEntity() {}

    public AppointmentAssigneeEntity(String appointmentId, String userId) {
        this.appointmentId = appointmentId;
        this.userId = userId;
    }

    public String getAppointmentId() { return appointmentId; }
    public void setAppointmentId(String appointmentId) { this.appointmentId = appointmentId; }

    public String getUserId() { return userId; }
    public void setUserId(String userId) { this.userId = userId; }

    public static class Key implements Serializable {
        private String appointmentId;
        private String userId;

        public Key() {}

        public Key(String appointmentId, String userId) {
            this.appointmentId = appointmentId;
            this.userId = userId;
        }

        public String getAppointmentId() { return appointmentId; }
        public void setAppointmentId(String appointmentId) { this.appointmentId = appointmentId; }

        public String getUserId() { return userId; }
        public void setUserId(String userId) { this.userId = userId; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (o == null || getClass() != o.getClass()) return false;
            Key key = (Key) o;
            return Objects.equals(appointmentId, key.appointmentId) &&
                    Objects.equals(userId, key.userId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(appointmentId, userId);
        }
    }
}
